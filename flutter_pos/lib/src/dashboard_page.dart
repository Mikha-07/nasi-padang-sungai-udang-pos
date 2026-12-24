import 'package:material_ui/material_ui.dart';

import 'analytics.dart';
import 'app_theme.dart';
import 'chart.dart';
import 'pos_store.dart';
import 'sales_pages.dart';
import 'ui_common.dart';

String _timeOf(int ms) {
  final t = restaurantTime(ms);
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class DashboardPage extends StatelessWidget {
  final PosStore store;
  final VoidCallback reports;
  const DashboardPage(this.store, {super.key, required this.reports});

  Widget metric(
    BuildContext context,
    String title,
    String value, {
    bool strong = false,
  }) => SizedBox(
    width: 176,
    height: 94,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: strong ? Theme.of(context).colorScheme.primary : null,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget line(
    BuildContext context,
    String title,
    String value, {
    bool strong = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: Text(title)),
        const SizedBox(width: 8),
        Flexible(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: strong ? Theme.of(context).colorScheme.primary : null,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final orders = store.get('orders');
    final expenses = store.get('expenses');
    final cashMovements = store.get('cashMovements');
    final cashSessions = store.get('cashSessions');
    final range = reportRange('DAY', 0);
    final report = SalesReport(
      orders,
      expenses,
      range,
    );
    final cash = cashSummaryJson(
      orders: orders,
      expenses: expenses,
      cashMovements: cashMovements,
      session: cashSessions.where((s) => s['id'] == today()).firstOrNull,
      date: today(),
    );
    final points = (report.graph.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key)))
        .map((e) => ChartPoint(e.key, e.value))
        .toList();
    final slips =
        orders
            .where(
              (o) =>
                  o['payment'] is Map &&
                  ['PAID', 'REFUNDED'].contains(o['status']),
            )
            .toList()
          ..sort(
            (a, b) => number((b['payment'] as Map)['paidAtMillis']).compareTo(
              number((a['payment'] as Map)['paidAtMillis']),
            ),
          );
    return ListView(
      children: [
        Heading(
          'Dashboard',
          dayString(range.start),
          action: FilledButton.icon(
            onPressed: reports,
            icon: const Icon(Icons.bar_chart),
            label: const Text('Reports'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            'Today so far. Total sales shows payments received before refunds; net sales subtracts refunds. Profit is not calculated on this screen.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            metric(context, 'Total sales', money(report.gross), strong: true),
            metric(context, 'Orders', '${report.payments}'),
            metric(context, 'Average order', money(report.average)),
            metric(context, 'Cash sales', money(report.cashSales)),
            metric(context, 'Non-cash sales', money(report.nonCashSales)),
            metric(context, 'Discounts', money(report.discounts)),
            metric(context, 'Refunds', money(report.refunds)),
            metric(context, 'Net sales', money(report.net), strong: true),
            metric(
              context,
              'Expected cash in drawer',
              money(cash.expected),
              strong: true,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Sales graph · today',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                XyChart(
                  points: points,
                  xAxisLabel: 'Time (hour of payment)',
                  yAxisLabel: 'Sales (RM)',
                  line: true,
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Cash position · today',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                line(context, 'Opening cash', money(cash.opening)),
                line(context, 'Cash In', money(cash.totalCashIn)),
                line(context, 'Cash Out', money(cash.totalCashOut)),
                line(
                  context,
                  'Expected cash in drawer',
                  money(cash.expected),
                  strong: true,
                ),
                line(
                  context,
                  'Counted cash',
                  cash.counted == null ? '—' : money(cash.counted!),
                ),
                line(
                  context,
                  'Discrepancy',
                  cash.discrepancy == null
                      ? '—'
                      : money(cash.discrepancy!),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Sales order slips',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                if (slips.isEmpty) const Text('No paid orders yet.'),
                for (final o in slips.take(12)) _SlipTile(store: store, order: o),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _SlipTile extends StatelessWidget {
  final PosStore store;
  final Json order;
  const _SlipTile({required this.store, required this.order});

  @override
  Widget build(BuildContext context) {
    final payment = order['payment'] as Map;
    final lines = rows(order['lines']);
    final calc = cashCalculation(order);
    return Card(
      color: context.jpos.tintCard,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => orderDetails(context, store, order),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Order ${orderNo(order)} · ${saleLabel(order)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Text(
                    money(number(order['totalSen'])),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Text(
                '${dayString(restaurantTime(number(payment['paidAtMillis'])))} ${_timeOf(number(payment['paidAtMillis']))} · Paid by ${label(payment['method'] as String?)}${order['status'] == 'REFUNDED' ? ' · Refunded' : ''}',
              ),
              if (lines.isNotEmpty)
                Text(
                  lines
                      .map((l) => '${l['quantity']} × ${l['itemName']}')
                      .join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                )
              else if (order['description'] != null)
                Text(order['description'].toString()),
              if (calc.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    calc,
                    style: TextStyle(
                      color: context.jpos.cashIn,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
