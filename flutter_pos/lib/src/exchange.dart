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

Future<String> askSalesAi(
  PosStore store,
  String question,
  String period,
  ReportRange range, {
  List<Map<String, String>> conversationHistory = const [],
}) async {
  final key = (store.setting('geminiApiKey') ?? '').trim();
  if (key.isEmpty) {
    throw Exception('Set your Gemini API key in Settings first.');
  }
  final modelSetting = (store.setting('geminiModel') ?? '').trim();
  final modelName = modelSetting.isEmpty ? 'gemini-3.5-flash-lite' : modelSetting;
  final baseSetting = (store.setting('geminiBaseUrl') ?? '').trim();
  final base = baseSetting.isEmpty
      ? 'https://generativelanguage.googleapis.com/v1beta'
      : baseSetting.replaceAll(RegExp(r'/+$'), '');
  final orders = store.get('orders');
  final expenses = store.get('expenses');
  final cashMovements = store.get('cashMovements');
  final report = SalesReport(
    orders,
    expenses,
    range,
  );
  final previousRangeValue = period == 'CUSTOM'
      ? previousRange(range)
      : reportRange(period, -1);
  final previous = SalesReport(
    orders,
    expenses,
    previousRangeValue,
  );
  final foods = report.foodQuantity.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final peak = report.graph.entries
      .where((e) => e.value > 0)
      .fold<MapEntry<String, int>?>(
        null,
        (m, e) => m == null || e.value > m.value ? e : m,
      );
  final single = range.dayCount == 1;
  final cashDay = single
      ? dayString(range.start)
      : dayString(restaurantTime(range.end.millisecondsSinceEpoch - 1));
  final cash = cashSummaryJson(
    orders: orders,
    expenses: expenses,
    cashMovements: cashMovements,
    session: store
        .get('cashSessions')
        .where((s) => s['id'] == cashDay)
        .firstOrNull,
    date: cashDay,
  );
  const instructions =
      'You are Johan, a friendly, capable assistant built into Johan POS for a restaurant. '
      'Have natural, helpful conversations: greet the user, answer ordinary questions, explain things, '
      'and help with restaurant operations. Do not force casual or general questions into sales analysis. '
      'Use the conversation history to understand references and follow-up questions. '
      'When a question concerns this restaurant or its performance, use the supplied POS business context. '
      'Use only supplied POS figures; never invent sales, costs, trends, weather, footfall or stock levels. '
      'State facts first, explain calculations when useful, and label assumptions clearly. '
      'When relevant, compare the current period with the supplied previous period and mention cash discrepancies. '
      'All money values in the business context are in sen (100 sen = RM1); report them in RM. '
      'Keep answers clear, friendly and concise, usually under 220 words. '
      'If the POS data cannot answer a question, say so. Do not claim to take actions or request sensitive personal information.';
  final payload = {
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
    'discountSen': report.discounts,
    'cashSalesSen': report.cashSales,
    'nonCashSalesSen': report.nonCashSales,
    'previousNetSen': previous.net,
    'previousGrossSen': previous.gross,
    'previousPayments': previous.payments,
    'previousRange': previousRangeValue.caption,
    'expensesSen': report.expenses,
    'byExpense': report.byExpense,
    'lowFoods': {
      for (final food in foods.reversed.take(5)) food.key: food.value,
    },
    'peakHour': peak?.key,
    'cash': {
      'date': cashDay,
      'opening': cash.opening,
      'cashSales': cash.cashSales,
      'otherCashIn': cash.otherCashIn,
      'cashOut': cash.cashOut,
      'cashRefunds': cash.cashRefunds,
      'expected': cash.expected,
      'counted': cash.counted,
      'discrepancy': cash.discrepancy,
    },
  };
  final response = await http
      .post(
        Uri.parse('$base/models/$modelName:generateContent'),
        headers: {'x-goog-api-key': key, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'system_instruction': {
            'parts': [
              {'text': instructions},
            ],
          },
          'contents': [
            ...conversationHistory
                .where((message) => (message['text'] ?? '').trim().isNotEmpty)
                .toList()
                .reversed
                .take(12)
                .toList()
                .reversed
                .map(
                  (message) => {
                    'role': message['role'] == 'assistant' ? 'model' : 'user',
                    'parts': [
                      {'text': message['text']!},
                    ],
                  },
                ),
            {
              'role': 'user',
              'parts': [
                {
                  'text': 'Latest question and current POS business context:\n${jsonEncode(payload)}',
                },
              ],
            },
          ],
          'generationConfig': {'maxOutputTokens': 900},
        }),
      )
      .timeout(const Duration(seconds: 45));
  if (response.statusCode != 200) {
    throw Exception('AI sales help could not respond. Try again later.');
  }
  final data = jsonDecode(response.body) as Map;
  final candidates = data['candidates'] as List? ?? const [];
  if (candidates.isEmpty) return '';
  final parts =
      (candidates.first['content']?['parts'] as List?) ?? const [];
  return parts
      .map((p) => (p as Map)['text']?.toString() ?? '')
      .join()
      .trim();
}

String _slipTime(int ms) {
  final t = restaurantTime(ms);
  return '${dayString(t)} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// Prints a sales order slip with the cash received and change calculation.
Future<void> printOrderSlip(Json order) async {
  final payment = order['payment'] is Map
      ? Map<String, dynamic>.from(order['payment'] as Map)
      : null;
  final doc = pw.Document();
  pw.Widget itemRow(String left, String right, {bool bold = false}) => pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Expanded(child: pw.Text(left)),
      pw.Text(
        right,
        style: pw.TextStyle(
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    ],
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.roll80,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(
            child: pw.Text(
              'Nasi Padang Sungai Udang',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Center(child: pw.Text('Sales order slip')),
          pw.SizedBox(height: 6),
          pw.Text(
            'Order ${orderNo(order)}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(saleLabel(order)),
          pw.Text(
            _slipTime(
              number(
                payment?['paidAtMillis'] ?? order['createdAtMillis'],
              ),
            ),
          ),
          pw.Divider(),
          for (final l in rows(order['lines']))
            itemRow(
              '${l['quantity']} × ${l['itemName']}',
              money(number(l['quantity']) * number(l['unitPriceSen'])),
            ),
          for (final c in rows(order['charges']))
            itemRow(
              c['description'].toString(),
              money(number(c['amountSen'])),
            ),
          if (number(order['discountSen']) > 0)
            itemRow('Discount', '-${money(number(order['discountSen']))}'),
          pw.Divider(),
          itemRow('Total', money(number(order['totalSen'])), bold: true),
          if (payment != null) ...[
            pw.SizedBox(height: 4),
            itemRow('Paid by', label(payment['method'] as String?)),
            if (payment['method'] == 'CASH') ...[
              itemRow(
                'Cash received',
                money(number(payment['amountReceivedSen'] ?? payment['amountSen'])),
              ),
              itemRow('Change', money(number(payment['changeSen']))),
              pw.SizedBox(height: 4),
              pw.Text(cashCalculation(order)),
            ],
          ],
          if (order['status'] == 'REFUNDED')
            pw.Text('Refunded: ${order['statusReason'] ?? ''}'),
          pw.SizedBox(height: 10),
          pw.Center(child: pw.Text('Thank you.')),
        ],
      ),
    ),
  );
  await Printing.layoutPdf(
    onLayout: (_) => doc.save(),
    name: 'J-POS ${orderNo(order)}',
  );
}

Future<void> printReport(
  SalesReport report,
  ReportRange range, {
  CashSummary? cash,
  String? cashDate,
  String? comparisonText,
  bool graph = true,
}) async {
  final doc = pw.Document();
  List<pw.Widget> section(String title, String help, Map<String, int> values) => [
    pw.SizedBox(height: 12),
    pw.Text(
      title,
      style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
    ),
    pw.Text(help, style: const pw.TextStyle(fontSize: 9)),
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
        pw.Text('Total sales (payments before refunds): ${money(report.gross)}'),
        pw.Text('Number of orders: ${report.payments}'),
        pw.Text('Average order value: ${money(report.average)}'),
        pw.Text('Cash sales: ${money(report.cashSales)}'),
        pw.Text('Non-cash sales: ${money(report.nonCashSales)}'),
        pw.Text('Total discounts: ${money(report.discounts)}'),
        pw.Text('Refunds: ${money(report.refunds)}'),
        pw.Text('Net sales: ${money(report.net)}'),
        if (comparisonText != null) pw.Text(comparisonText),
        if (cash != null) ...[
          pw.SizedBox(height: 12),
          pw.Text(
            'Cash flow report · ${cashDate ?? cash.date}',
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text('Opening cash: ${money(cash.opening)}'),
          pw.Text('Cash In: ${money(cash.totalCashIn)}'),
          pw.Text('Cash Out: ${money(cash.totalCashOut)}'),
          pw.Text('Expected cash balance: ${money(cash.expected)}'),
          pw.Text(
            'Actual counted cash: ${cash.counted == null ? 'Not counted yet' : money(cash.counted!)}',
          ),
          pw.Text(
            'Cash discrepancy: ${cash.discrepancy == null ? 'Not available' : money(cash.discrepancy!)}',
          ),
        ],
        ...section(
          'Sales by payment method',
          'Total payments received before refunds.',
          report.byMethod,
        ),
        ...section(
          'Sales by order type',
          'Total payments received before refunds.',
          report.byChannel,
        ),
        ...section(
          'Product revenue',
          'Itemised order lines before refunds. Quick totals are excluded.',
          report.foodRevenue,
        ),
        if (report.expenses > 0) ...[
          ...section(
            'Recorded expenses (Cash Out)',
            'Dated in this period, excluding voids.',
            report.byExpense,
          ),
          pw.Text('Total Cash Out: ${money(report.expenses)}'),
        ],
        if (graph && report.graph.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          pw.Text(
            'Sales graph data (X: ${range.dayCount == 1 ? 'time' : 'date'}, Y: sales RM)',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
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
                  report.graph.values.fold<int>(
                    1,
                    (a, b) => a > b ? a : b,
                  ),
              color: PdfColors.teal,
            ),
          ],
        ],
      ],
    ),
  );
  await Printing.layoutPdf(onLayout: (_) => doc.save(), name: 'J-POS sales');
}
