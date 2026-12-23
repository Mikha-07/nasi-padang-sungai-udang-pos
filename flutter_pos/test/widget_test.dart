import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jpos/main.dart';
import 'package:jpos/src/analytics.dart';
import 'package:jpos/src/pos_store.dart';

class MemoryStore extends PosStore {
  final Map<String, List<Json>> data = {for (final k in kinds) k: []};
  @override
  Future<void> createOrder(Json order) => save('orders', order);
  @override
  Future<void> patchOrder(
    String id,
    String expectedStatus,
    Json changes,
  ) async {
    final order = data['orders']!.firstWhere((o) => o['id'] == id);
    if (order['status'] != expectedStatus) throw StateError('Order changed.');
    await save('orders', {...order, ...changes});
  }

  @override
  List<Json> get(String kind) => List.of(data[kind] ?? []);
  @override
  Future<void> save(String kind, Json item) async {
    data[kind]!.removeWhere((e) => e['id'] == item['id']);
    data[kind]!.add(item);
    notifyListeners();
  }
}

void main() {
  test('reports use payment and refund dates and exclude voided expenses', () {
    final paid = DateTime.utc(2026, 12, 22, 1).millisecondsSinceEpoch;
    final refunded = DateTime.utc(2026, 12, 23, 1).millisecondsSinceEpoch;
    final orders = <Json>[
      {
        'id': 'a',
        'status': 'REFUNDED',
        'channel': 'DELIVERY',
        'deliveryPartner': 'GRABFOOD',
        'statusChangedAtMillis': refunded,
        'payment': {'amountSen': 1700, 'method': 'CASH', 'paidAtMillis': paid},
        'lines': [
          {'itemName': 'Ayam', 'quantity': 2, 'unitPriceSen': 800},
        ],
      },
    ];
    final out = <Json>[
      {'category': 'STOCK', 'amountSen': 500, 'date': '2026-12-23'},
      {
        'category': 'RENT',
        'amountSen': 300,
        'date': '2026-12-23',
        'voided': true,
      },
    ];
    final range = reportRange('DAY', 0, DateTime.utc(2026, 12, 23));
    final report = SalesReport(orders, out, range);
    expect(report.gross, 0);
    expect(report.net, -1700);
    expect(report.expenses, 500);
    final previous = SalesReport(
      orders,
      out,
      reportRange('DAY', -1, DateTime.utc(2026, 12, 23)),
    );
    expect(previous.byChannel['Delivery · GrabFood'], 1700);
    expect(previous.foodQuantity['Ayam'], 2);
    expect(previous.graph['09:00'], 1700);
  });
  test('validates snapshot and money input', () {
    expect(parseMoney('12.50'), 1250);
    expect(parseMoney('-1'), isNull);
    expect(
      () => PosStore.validateImport({'format': 'other'}),
      throwsFormatException,
    );
  });
  testWidgets('iPad opens order slips and records a quick order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryStore();
    await tester.pumpWidget(JposApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Order slips'), findsWidgets);
    await tester.tap(find.text('New order'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quick total'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '17.00');
    await tester.ensureVisible(find.text('Create order'));
    await tester.tap(find.text('Create order'));
    await tester.pumpAndSettle();
    expect(store.get('orders').single['totalSen'], 1700);
    expect(store.get('orders').single['status'], 'UNPAID');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('iPad floor zoom and payment free an occupied table', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryStore();
    await store.save('tables', {'id': 't1', 'number': '1', 'name': 'Table 1'});
    await store.save('orders', {
      'id': 'order-1234',
      'tableId': 't1',
      'channel': 'DINE_IN',
      'status': 'UNPAID',
      'totalSen': 1700,
      'createdAtMillis': 1,
      'lines': [
        {'itemName': 'Ayam', 'quantity': 1, 'unitPriceSen': 1700},
      ],
    });
    await tester.pumpWidget(JposApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sales'));
    await tester.pumpAndSettle();
    expect(find.text('1 × Ayam'), findsOneWidget);
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    await tester.tap(find.textContaining('Occupied'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order ORDER-12'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm payment'));
    await tester.pumpAndSettle();
    expect(store.get('orders').single['status'], 'PAID');
    expect(find.text('Available'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
