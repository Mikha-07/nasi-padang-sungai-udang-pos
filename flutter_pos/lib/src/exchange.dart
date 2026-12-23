import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'analytics.dart';
import 'pos_store.dart';

Future<void> exportData(PosStore store, {bool catalog = false}) async {
  final data = catalog ? store.catalog() : store.snapshot();
  await FilePicker.saveFile(
    fileName: catalog ? 'jpos-catalog.json' : 'jpos-snapshot.json',
    mimeType: 'application/json',
    bytes: Uint8List.fromList(utf8.encode(jsonEncode(data))),
  );
}

Future<Json?> pickData() async {
  final result = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: ['json'],
  );
  if (result == null) return null;
  final decoded = jsonDecode(utf8.decode(await result.readAsBytes()));
  if (decoded is! Map) throw const FormatException('Invalid J-POS file.');
  final data = Map<String, dynamic>.from(decoded);
  PosStore.validateImport(data);
  return data;
}

Future<void> _exchangeQueue = Future<void>.value();

Future<void> _enqueueExchange(Future<void> Function() action) {
  final job = _exchangeQueue.then((_) => action());
  _exchangeQueue = job.catchError((Object _) {});
  return job;
}

Future<void> syncData(PosStore store, String endpoint) =>
    _enqueueExchange(() => _syncData(store, endpoint));

Future<void> _syncData(PosStore store, String endpoint) async {
  final uri = Uri.tryParse(endpoint.trim().replaceFirst(RegExp(r'/+$'), ''));
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    throw const FormatException('Enter a full HTTPS service address.');
  }
  final device = store.setting('deviceId') ?? newId();
  if (store.setting('deviceId') == null) {
    await store.setSetting('deviceId', device);
  }
  final url = uri.toString();
  if (store.setting('endpoint') != url) {
    await store.setSetting('endpoint', url);
    await store.setSetting('revision', '');
    await store.setSetting('catalogBaseline', '');
    await store.setSetting('outbox', '');
    await store.setSetting('conflict', '');
  }
  Json request;
  final queued = store.setting('outbox') ?? '';
  if (queued.isNotEmpty) {
    request = Map<String, dynamic>.from(jsonDecode(queued) as Map);
  } else {
    request = {
      'eventId': newId(),
      'deviceId': device,
      'baseCatalogRevision': int.tryParse(store.setting('revision') ?? ''),
      'catalogChanged':
          (store.setting('conflict') ?? '').isEmpty &&
          store.catalogHash() != store.setting('catalogBaseline'),
      'snapshot': store.snapshot(),
    };
    await store.setSetting('outbox', jsonEncode(request));
  }
  final response = await http
      .post(
        Uri.parse('$url/api/tablet-sync'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(request),
      )
      .timeout(const Duration(seconds: 60));
  if (response.statusCode != 200) {
    throw Exception('Sync could not finish. The pending copy will be retried.');
  }
  final body = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  final remoteCatalog = Map<String, dynamic>.from(body['catalog'] as Map);
  final sent = Map<String, dynamic>.from(request['snapshot'] as Map);
  final localChanged = store.catalogHash() != store.catalogHash(sent);
  final conflict =
      body['catalogConflict'] == true ||
      (store.setting('conflict') ?? '').isNotEmpty ||
      (localChanged &&
          store.catalogHash(remoteCatalog) != store.catalogHash(sent));
  if (conflict) {
    await store.setSetting('conflict', jsonEncode(remoteCatalog));
    await store.setSetting(
      'conflictRevision',
      body['catalogRevision'].toString(),
    );
  } else {
    if (!localChanged &&
        store.catalogHash() != store.catalogHash(remoteCatalog)) {
      await store.mergeImport(remoteCatalog, replaceCatalog: true);
    }
    await store.setSetting('revision', body['catalogRevision'].toString());
    await store.setSetting('catalogBaseline', store.catalogHash(remoteCatalog));
  }
  // Older services return expenses only. Newer services also return orders and tables.
  final merged = store.snapshot();
  for (final k in ['orders', 'tables', 'expenses']) {
    if (body[k] is List) {
      merged[k] = body[k];
    } else {
      merged[k] = <Json>[];
    }
  }
  await store.mergeImport(merged);
  await store.setSetting('outbox', '');
  await store.setSetting('lastSync', nowMs().toString());
}

Future<void> resolveCatalog(PosStore store, bool useRemote) =>
    _enqueueExchange(() => _resolveCatalog(store, useRemote));

Future<void> _resolveCatalog(PosStore store, bool useRemote) async {
  final raw = store.setting('conflict') ?? '';
  if (raw.isEmpty) return;
  final remote = Map<String, dynamic>.from(jsonDecode(raw) as Map);
  if (useRemote) await store.mergeImport(remote, replaceCatalog: true);
  await store.setSetting('catalogBaseline', store.catalogHash(remote));
  await store.setSetting('revision', store.setting('conflictRevision') ?? '');
  await store.setSetting('conflict', '');
}

Future<String> askSalesAi(
  PosStore store,
  String question,
  String period,
  ReportRange range,
) async {
  final endpoint = Uri.tryParse(store.setting('endpoint') ?? '');
  if (endpoint == null || endpoint.scheme != 'https' || endpoint.host.isEmpty) {
    throw Exception('Set up the service in Data exchange first.');
  }
  final report = SalesReport(store.get('orders'), [], range);
  final foods = report.foodQuantity.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final response = await http
      .post(
        Uri.parse(
          '${endpoint.toString().replaceFirst(RegExp(r'/+$'), '')}/api/sales-advice',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'question': question,
          'period': period,
          'dateRange': range.caption,
          'grossSen': report.gross,
          'refundSen': report.refunds,
          'netSen': report.net,
          'payments': report.payments,
          'byChannel': report.byChannel,
          'byMethod': report.byMethod,
          'topFoods': {for (final food in foods.take(15)) food.key: food.value},
        }),
      )
      .timeout(const Duration(seconds: 45));
  if (response.statusCode == 503) {
    throw Exception('AI sales help is not configured on the service.');
  }
  if (response.statusCode != 200) {
    throw Exception('AI sales help could not respond. Try again later.');
  }
  final data = jsonDecode(response.body) as Map;
  return data['answer'] as String;
}

Future<void> printReport(
  SalesReport report,
  ReportRange range,
  bool includeExpenses,
  bool graph,
) async {
  final doc = pw.Document();
  List<pw.Widget> section(String title, Map<String, int> values) => [
    pw.SizedBox(height: 12),
    pw.Text(
      title,
      style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
    ),
    for (final entry in values.entries)
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Flexible(child: pw.Text(entry.key)),
          pw.Text(money(entry.value)),
        ],
      ),
  ];
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (_) => [
        pw.Text(
          'J-POS | Nasi Padang Sungai Udang',
          style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text('Sales report · ${range.caption}'),
        pw.SizedBox(height: 12),
        pw.Text('Gross sales: ${money(report.gross)}'),
        pw.Text('Refunds: ${money(report.refunds)}'),
        pw.Text('Net sales: ${money(report.net)}'),
        pw.Text('Payments: ${report.payments}'),
        pw.Text('Average payment: ${money(report.average)}'),
        ...section('Sales by order type', report.byChannel),
        ...section('Sales by payment method', report.byMethod),
        ...section('Food sold before refunds', report.foodRevenue),
        if (includeExpenses) ...[
          ...section('Recorded expenses', report.byExpense),
          pw.Text('Money out: ${money(report.expenses)}'),
          pw.Text(
            'Net sales less recorded expenses: ${money(report.net - report.expenses)}',
          ),
        ],
        if (graph && report.graph.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          pw.Text('Gross sales graph'),
          for (final entry
              in (report.graph.entries.toList()
                ..sort((a, b) => a.key.compareTo(b.key)))) ...[
            pw.Text(
              '${entry.key} · ${money(entry.value)}',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.Container(
              height: 5,
              width:
                  400 *
                  entry.value /
                  report.graph.values.reduce((a, b) => a > b ? a : b),
              color: PdfColors.teal,
            ),
          ],
        ],
      ],
    ),
  );
  await Printing.layoutPdf(onLayout: (_) => doc.save(), name: 'J-POS sales');
}
