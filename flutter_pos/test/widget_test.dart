import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jpos/main.dart';
import 'package:jpos/src/analytics.dart';
import 'package:jpos/src/pos_store.dart';

class MemoryStore extends PosStore {
  final Map<String, List<Json>> data = {for (final k in kinds) k: []};
  final Map<String, String> settings = {};
  @override
  Future<void> createOrder(Json order, {String actor = 'Staff'}) async {
    final withNumber = {
      ...order,
      'orderNo':
          '${orderPrefix(order)}-${dayString(restaurantTime()).replaceAll('-', '')}-${(data['orders']!.length + 1).toString().padLeft(3, '0')}',
      'discountSen': order['discountSen'] ?? 0,
    };
    if (withNumber['channel'] == 'DINE_IN' && withNumber['tableId'] is String) {
      final table = data['tables']!
          .where((t) => t['id'] == withNumber['tableId'])
          .firstOrNull;
      if (table != null) {
        await save('tables', {...table, 'occupied': true, 'updatedAtMillis': nowMs()});
      }
    }
    await save('orders', withNumber);
  }

  @override
  Future<void> patchOrder(
    String id,
    String expectedStatus,
    Json changes, {
    String actor = 'Staff',
  }) async {
    final order = data['orders']!.firstWhere((o) => o['id'] == id);
    if (order['status'] != expectedStatus) throw StateError('Order changed.');
    await save('orders', {...order, ...changes});
  }

  @override
  Future<void> recordPayment(
    String id,
    String method, {
    int? amountReceivedSen,
    String actor = 'Staff',
  }) async {
    final order = data['orders']!.firstWhere((o) => o['id'] == id);
    if (order['status'] != 'UNPAID') throw StateError('Order changed.');
    final total = number(order['totalSen']);
    if (method == 'CASH' &&
        (amountReceivedSen == null || amountReceivedSen < total)) {
      throw StateError('Cash received must be at least ${money(total)}.');
    }
    final received = method == 'CASH' ? amountReceivedSen! : total;
    final now = nowMs();
    await save('orders', {
      ...order,
      'status': 'PAID',
      'statusChangedAtMillis': now,
      'updatedAtMillis': now,
      'payment': {
        'amountSen': total,
        'method': method,
        'paidAtMillis': now,
        'amountReceivedSen': received,
        'changeSen': received - total,
      },
    });
  }

  @override
  Future<void> freeTable(String id, {String actor = 'Staff'}) async {
    final table = data['tables']!.firstWhere((t) => t['id'] == id);
    if (data['orders']!.any(
      (o) => o['tableId'] == id && o['status'] == 'UNPAID',
    )) {
      throw StateError('This table has unpaid orders.');
    }
    await save('tables', {...table, 'occupied': false, 'updatedAtMillis': nowMs()});
  }

  @override
  Future<void> resetHistory({
    String? operator,
    String? name,
    String? actor,
    String? reason,
  }) async {
    for (final k in [
      'orders',
      'expenses',
      'cashMovements',
      'cashSessions',
      'reportingPeriods',
      'auditLog',
    ]) {
      data[k] = [];
    }
    if (data['tables'] != null) {
      data['tables'] = data['tables']!
          .map((t) => {...t, 'occupied': false, 'updatedAtMillis': nowMs()})
          .toList();
    }
    settings.removeWhere(
      (key, _) => key.startsWith('orderSeq:') || key == 'periodStartMillis',
    );
    notifyListeners();
  }

  @override
  Future<void> save(String kind, Json item) async {
    data[kind]!.removeWhere((e) => e['id'] == item['id']);
    data[kind]!.add(item);
    notifyListeners();
  }

  @override
  List<Json> get(String kind) => List.of(data[kind] ?? []);
  @override
  String? setting(String key) => settings[key];
  @override
  Future<void> setSetting(String key, String value) async {
    settings[key] = value;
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
        'discountSen': 200,
        'statusChangedAtMillis': refunded,
        'payment': {
          'amountSen': 1700,
          'method': 'CASH',
          'paidAtMillis': paid,
          'amountReceivedSen': 2000,
          'changeSen': 300,
        },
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
    expect(previous.discounts, 200);
    expect(previous.cashSales, 1700);
    expect(previous.nonCashSales, 0);
  });

  test('cash summary keeps sales revenue separate from cash deposits', () {
    final now = DateTime.utc(2026, 12, 23, 3).millisecondsSinceEpoch;
    final orders = <Json>[
      {
        'id': 'o1',
        'status': 'PAID',
        'payment': {
          'amountSen': 1850,
          'method': 'CASH',
          'paidAtMillis': now,
          'amountReceivedSen': 2000,
          'changeSen': 150,
        },
      },
      {
        'id': 'o2',
        'status': 'PAID',
        'payment': {
          'amountSen': 5000,
          'method': 'DUITNOW_QR',
          'paidAtMillis': now,
        },
      },
    ];
    final movements = <Json>[
      {
        'id': 'm1',
        'direction': 'IN',
        'category': 'DEPOSIT',
        'amountSen': 10000,
        'date': '2026-12-23',
        'voided': false,
        'createdAtMillis': now,
      },
      {
        'id': 'm2',
        'direction': 'OUT',
        'category': 'PURCHASE',
        'amountSen': 3000,
        'date': '2026-12-23',
        'voided': false,
        'createdAtMillis': now,
      },
    ];
    final cash = cashSummaryJson(
      orders: orders,
      expenses: const [],
      cashMovements: movements,
      session: {'id': '2026-12-23', 'openingCashSen': 20000},
      date: '2026-12-23',
    );
    expect(cash.cashSales, 1850);
    expect(cash.otherCashIn, 10000);
    expect(cash.totalCashIn, 11850);
    expect(cash.cashOut, 3000);
    expect(cash.expected, 20000 + 11850 - 3000);
    expect(cash.counted, isNull);
  });

  test('product share and change wording use real totals', () {
    expect(describeChange(1500, 1000), contains('Increased by RM5.00'));
    expect(describeChange(500, 1000), contains('Decreased by RM5.00'));
    expect(describeChange(1000, 1000), 'No change');
  });

  test('validates snapshot and money input', () {
    expect(parseMoney('12.50'), 1250);
    expect(parseMoney('-1'), isNull);
    expect(
      () => PosStore.validateImport({'format': 'other'}),
      throwsFormatException,
    );
  });

  test('order numbers use type prefix, date and daily sequence', () {
    final order = {
      'id': 'abcdef123456',
      'channel': 'DINE_IN',
      'kind': 'ITEMISED',
    };
    expect(orderPrefix(order), 'DIN');
    expect(orderPrefix({...order, 'channel': 'TAKEAWAY'}), 'TAK');
    expect(orderPrefix({...order, 'kind': 'QUICK_TOTAL'}), 'QCK');
    expect(orderPrefix({...order, 'channel': 'EVENT'}), 'EVT');
    expect(orderNo({'id': 'abcdef123456', 'orderNo': 'DIN-20261223-001'}),
        'DIN-20261223-001');
  });

  test('table occupancy is separate from payment status', () {
    final table = {'id': 't1', 'occupied': true};
    final orders = <Json>[
      {'id': 'o1', 'tableId': 't1', 'status': 'PAID'},
    ];
    expect(isTableOccupied(table, orders), isTrue);
    expect(isTableOccupied({...table, 'occupied': false}, orders), isFalse);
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
    expect(find.text('Dashboard'), findsWidgets);
    await tester.tap(find.text('Cashier'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Order slips'));
    await tester.pumpAndSettle();
    expect(find.text('Order slips'), findsWidgets);
    await tester.tap(find.text('New order'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quick total'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '17.00');
    await tester.ensureVisible(find.text('Create & pay'));
    await tester.tap(find.text('Create & pay'));
    await tester.pumpAndSettle();
    expect(store.get('orders').single['totalSen'], 1700);
    expect(store.get('orders').single['status'], 'UNPAID');
    expect(store.get('orders').single['orderNo'], startsWith('QCK-'));
    // Pay straight away from the new order page.
    await tester.enterText(
      find.widgetWithText(TextField, 'Cash received (RM)'),
      '20.00',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Calculation: RM20.00 − RM17.00 = RM3.00'),
      findsOneWidget,
    );
    await tester.tap(find.text('Confirm payment'));
    await tester.pumpAndSettle();
    expect(store.get('orders').single['status'], 'PAID');
    expect(
      (store.get('orders').single['payment'] as Map)['changeSen'],
      300,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('iPad cash payment records change and table stays red until customer leaves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryStore();
    await store.save('tables', {
      'id': 't1',
      'number': '1',
      'name': 'Table 1',
      'occupied': true,
    });
    await store.save('orders', {
      'id': 'order-1234',
      'orderNo': 'DIN-20261223-001',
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
    await tester.tap(find.text('Cashier'));
    await tester.pumpAndSettle();
    expect(find.text('1 × Ayam'), findsOneWidget);
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    await tester.tap(find.textContaining('Occupied'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order DIN-20261223-001'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record payment'));
    await tester.pumpAndSettle();
    // Confirm stays disabled until enough cash is entered.
    final confirm = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Confirm payment'),
    );
    expect(confirm.onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, '20.00');
    await tester.pumpAndSettle();
    expect(find.text('Change to return: RM3.00'), findsOneWidget);
    expect(
      find.text('Calculation: RM20.00 − RM17.00 = RM3.00'),
      findsOneWidget,
    );
    await tester.tap(find.text('Confirm payment'));
    await tester.pumpAndSettle();
    expect(store.get('orders').single['status'], 'PAID');
    expect(
      (store.get('orders').single['payment'] as Map)['changeSen'],
      300,
    );
    expect(isTableOccupied(store.get('tables').single, store.get('orders')), isTrue);
    // The table stays red after payment until the cashier marks the customer as left.
    expect(find.text('Customer seated'), findsOneWidget);
    await tester.tap(find.text('Customer seated'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customer left (free table)'));
    await tester.pumpAndSettle();
    expect(find.text('Available'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('iPad dashboard shows sales, graph and cash slip calculation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryStore();
    final now = nowMs();
    await store.save('orders', {
      'id': 'dash-order',
      'orderNo': 'DIN-${today().replaceAll('-', '')}-001',
      'channel': 'DINE_IN',
      'status': 'PAID',
      'totalSen': 1700,
      'discountSen': 0,
      'createdAtMillis': now,
      'updatedAtMillis': now,
      'statusChangedAtMillis': now,
      'lines': [
        {'itemName': 'Ayam', 'quantity': 1, 'unitPriceSen': 1700},
      ],
      'payment': {
        'amountSen': 1700,
        'method': 'CASH',
        'paidAtMillis': now,
        'amountReceivedSen': 2000,
        'changeSen': 300,
      },
    });
    await tester.pumpWidget(JposApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Sales graph · today'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    final dashboardScroll = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Sales order slips'),
      250,
      scrollable: dashboardScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('Sales order slips'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Cash received RM20.00'),
      250,
      scrollable: dashboardScroll,
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Cash received RM20.00 − Total RM17.00 = Change RM3.00',
      ),
      findsOneWidget,
    );
    await tester.tap(find.textContaining('Order DIN-'));
    await tester.pumpAndSettle();
    expect(find.text('Print slip'), findsOneWidget);
    expect(
      find.text('Calculation: RM20.00 − RM17.00 = RM3.00'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('color theme switches in settings and default is white and orange', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryStore();
    await tester.pumpWidget(JposApp(store: store));
    await tester.pumpAndSettle();
    final theme = Theme.of(tester.element(find.byType(Scaffold).first));
    expect(theme.scaffoldBackgroundColor, const Color(0xffffffff));
    expect(theme.colorScheme.primary, const Color(0xffbf5b24));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Color theme'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(store.setting('theme'), 'dark');
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('iPad sales page includes order slips', (tester) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryStore();
    await store.save('orders', {
      'id': 'slip-order',
      'orderNo': 'TAK-20261223-001',
      'channel': 'TAKEAWAY',
      'status': 'UNPAID',
      'totalSen': 900,
      'createdAtMillis': 1,
      'lines': [
        {'itemName': 'Roti', 'quantity': 1, 'unitPriceSen': 900},
      ],
    });
    await tester.pumpWidget(JposApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cashier'));
    await tester.pumpAndSettle();
    expect(find.text('Order slips (1)'), findsOneWidget);
    await tester.tap(find.text('Order slips (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Order TAK-20261223-001'), findsOneWidget);
    expect(find.text('1 × Roti'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
