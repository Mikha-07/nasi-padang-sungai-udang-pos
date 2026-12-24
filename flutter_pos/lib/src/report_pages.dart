import 'package:material_ui/material_ui.dart';

import 'analytics.dart';
import 'app_theme.dart';
import 'chart.dart';
import 'exchange.dart';
import 'pos_store.dart';
import 'sales_pages.dart';
import 'ui_common.dart';

class ReportsPage extends StatefulWidget {
  final PosStore store;
  final VoidCallback exchange;
  const ReportsPage(this.store, {super.key, required this.exchange});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  String period = 'DAY';
  int offset = 0;
  bool byRevenue = true;
  late DateTime customStart, customEnd;
  String cashDate = today();

  @override
  void initState() {
    super.initState();
    final d = restaurantTime();
    customStart = DateTime.utc(d.year, d.month, d.day);
    customEnd = customStart;
  }

  ReportRange get range => period == 'CUSTOM'
      ? customReportRange(
          customStart,
          customEnd.isBefore(customStart) ? customStart : customEnd,
        )
      : reportRange(period, offset);

  ReportRange get previousRangeForPeriod => period == 'CUSTOM'
      ? previousRange(range)
      : reportRange(period, offset - 1);

  Future<void> pickCustom(bool start) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? customStart : customEnd,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2035, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() {
        if (start) {
          customStart = DateTime.utc(picked.year, picked.month, picked.day);
          if (customEnd.isBefore(customStart)) customEnd = customStart;
        } else {
          customEnd = DateTime.utc(picked.year, picked.month, picked.day);
        }
      });
    }
  }

  String shiftCashDate(int days) => dayString(
    DateTime.parse(cashDate).add(Duration(days: days)),
  );

  Widget figure(
    BuildContext context,
    String title,
    String value,
    String _, {
    bool bold = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ],
    ),
  );

  Widget comparison(
    BuildContext context,
    String title,
    int current,
    int previous, {
    bool isMoney = true,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title)),
            Text(
              '${isMoney ? money(current) : current} vs ${isMoney ? money(previous) : previous}',
            ),
          ],
        ),
        Text(
          describeChange(current, previous),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );

  Widget breakdown(
    BuildContext context,
    String title,
    String _,
    Map<String, int> values,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (values.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('No entries.'),
            ),
          for (final e in values.entries)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(child: Text(e.key)),
                  Text(money(e.value)),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final orders = store.get('orders');
    final expenses = store.get('expenses');
    final cashMovements = store.get('cashMovements');
    final cashSessions = store.get('cashSessions');
    final activeRange = range;
    final previousRangeValue = previousRangeForPeriod;
    final report = SalesReport(
      orders,
      expenses,
      activeRange,
    );
    final previous = SalesReport(
      orders,
      expenses,
      previousRangeValue,
    );
    final session = cashSessions
        .where((s) => s['id'] == cashDate)
        .firstOrNull;
    final cash = cashSummaryJson(
      orders: orders,
      expenses: expenses,
      cashMovements: cashMovements,
      session: session,
      date: cashDate,
    );
    final flow = cashFlowSeries(
      orders: orders,
      expenses: expenses,
      cashMovements: cashMovements,
      range: activeRange,
    );
    final comparisonText =
        'Net sales compared with previous period (${previousRangeValue.caption}): ${describeChange(report.net, previous.net)}.';
    final salesPoints = (report.graph.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key)))
        .map((e) => ChartPoint(e.key, e.value))
        .toList();
    final foodTotal = report.foodRevenue.values.fold<int>(0, (a, b) => a + b);
    final food = (byRevenue ? report.foodRevenue : report.foodQuantity).entries
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final xLabel = activeRange.dayCount == 1 ? 'Time (hour of payment)' : 'Date';
    return ListView(
      children: [
        Heading(
          'Sales reports',
          '',
          action: Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => attempt(
                  context,
                  () => printReport(
                    report,
                    activeRange,
                    cash: cash,
                    cashDate: cashDate,
                    comparisonText: comparisonText,
                    graph: true,
                  ),
                ),
                icon: const Icon(Icons.print),
                label: const Text('Print'),
              ),
              IconButton(
                tooltip: 'Data exchange',
                onPressed: widget.exchange,
                icon: const Icon(Icons.sync),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final p in [
              ('DAY', 'Day'),
              ('WEEK', 'Week'),
              ('MONTH', 'Month'),
              ('CUSTOM', 'Custom dates'),
            ])
              ChoiceChip(
                label: Text(p.$2),
                selected: period == p.$1,
                onSelected: (_) => setState(() {
                  period = p.$1;
                  if (period != 'CUSTOM') offset = 0;
                }),
              ),
          ],
        ),
        if (period == 'CUSTOM')
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => pickCustom(true),
                icon: const Icon(Icons.calendar_today),
                label: Text('From ${dayString(customStart)}'),
              ),
              OutlinedButton.icon(
                onPressed: () => pickCustom(false),
                icon: const Icon(Icons.calendar_today),
                label: Text('To ${dayString(customEnd)}'),
              ),
              if (customEnd.isBefore(customStart))
                const Text(
                  'End date must be on or after the start date.',
                  style: TextStyle(color: Colors.red),
                ),
            ],
          )
        else
          Row(
            children: [
              IconButton(
                tooltip: 'Previous period',
                onPressed: () => setState(() => offset--),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  activeRange.caption,
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                tooltip: 'Next period',
                onPressed: offset < 0 ? () => setState(() => offset++) : null,
                icon: const Icon(Icons.chevron_right),
              ),
              if (offset != 0)
                TextButton(
                  onPressed: () => setState(() {
                    period = 'DAY';
                    offset = 0;
                  }),
                  child: const Text('Today'),
                ),
            ],
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Sales overview · ${activeRange.caption}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                figure(
                  context,
                  'Total sales',
                  money(report.gross),
                  'All payments received in this period, after discounts and before refunds.',
                  bold: true,
                ),
                figure(
                  context,
                  'Number of orders',
                  '${report.payments}',
                  'Paid orders (including orders refunded later) with payment in this period.',
                ),
                figure(
                  context,
                  'Average order value',
                  money(report.average),
                  'Total sales divided by the number of orders.',
                ),
                figure(
                  context,
                  'Cash sales',
                  money(report.cashSales),
                  'Payments received in cash in this period.',
                ),
                figure(
                  context,
                  'Non-cash sales',
                  money(report.nonCashSales),
                  'Card, QR and other non-cash payments. These do not enter physical cash.',
                ),
                figure(
                  context,
                  'Total discounts',
                  money(report.discounts),
                  'Discounts already taken off the paid orders. This is information, not an extra subtraction.',
                ),
                figure(
                  context,
                  'Refunds',
                  money(report.refunds),
                  'Full refunds issued in this period, counted on the refund date.',
                ),
                figure(
                  context,
                  'Net sales',
                  money(report.net),
                  'Total sales less refunds.',
                  bold: true,
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Comparison with previous period',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                comparison(
                  context,
                  'Net sales',
                  report.net,
                  previous.net,
                ),
                comparison(
                  context,
                  'Total sales',
                  report.gross,
                  previous.gross,
                ),
                comparison(
                  context,
                  'Number of orders',
                  report.payments,
                  previous.payments,
                  isMoney: false,
                ),
                comparison(
                  context,
                  'Average order value',
                  report.average,
                  previous.average,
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
                  'Sales graph',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                XyChart(
                  points: salesPoints,
                  xAxisLabel: xLabel,
                  yAxisLabel: 'Sales (RM)',
                  line: true,
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Cash flow report',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous day',
                      onPressed: () => setState(
                        () => cashDate = shiftCashDate(-1),
                      ),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        cashDate,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next day',
                      onPressed: cashDate.compareTo(today()) >= 0
                          ? null
                          : () => setState(() => cashDate = shiftCashDate(1)),
                      icon: const Icon(Icons.chevron_right),
                    ),
                    TextButton(
                      onPressed: () => setState(() => cashDate = today()),
                      child: const Text('Today'),
                    ),
                  ],
                ),
                if (session == null)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text('No opening cash set.'),
                  ),
                figure(
                  context,
                  'Opening cash',
                  money(cash.opening),
                  'Cash in the drawer at the start of the day.',
                ),
                figure(
                  context,
                  'Cash In',
                  money(cash.totalCashIn),
                  'Cash sales ${money(cash.cashSales)} plus other Cash In ${money(cash.otherCashIn)}.',
                  bold: true,
                ),
                figure(
                  context,
                  'Cash Out',
                  money(cash.totalCashOut),
                  'Expenses and withdrawals ${money(cash.cashOut)} plus cash refunds ${money(cash.cashRefunds)}.',
                  bold: true,
                ),
                figure(
                  context,
                  'Expected cash balance',
                  money(cash.expected),
                  'Opening cash plus Cash In less Cash Out.',
                  bold: true,
                ),
                figure(
                  context,
                  'Actual counted cash',
                  cash.counted == null ? 'Not counted yet' : money(cash.counted!),
                  'The amount counted in the drawer at closing.',
                ),
                figure(
                  context,
                  'Cash discrepancy',
                  cash.discrepancy == null
                      ? 'Not available'
                      : money(cash.discrepancy!),
                  'Counted cash less expected cash. Positive means extra cash; negative means short.',
                  bold: true,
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
                  'Cash flow graph',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                XyChart(
                  points: flow
                      .map(
                        (p) => ChartPoint(
                          p.label,
                          p.cashIn,
                          negativeSen: p.cashOut,
                        ),
                      )
                      .toList(),
                  xAxisLabel: activeRange.dayCount == 1 ? 'Time' : 'Date',
                  yAxisLabel: 'Amount (RM)',
                  color: context.jpos.cashIn,
                  positiveLegend: 'Cash In',
                  negativeLegend: 'Cash Out',
                ),
              ],
            ),
          ),
        ),
        breakdown(
          context,
          'Sales by payment method',
          'Total payments received before refunds. Only Cash enters the cash drawer.',
          report.byMethod,
        ),
        breakdown(
          context,
          'Sales by order type',
          'Total payments received before refunds, grouped by dine-in, takeaway, delivery or event.',
          report.byChannel,
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Product performance',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('By revenue'),
                      selected: byRevenue,
                      onSelected: (_) => setState(() => byRevenue = true),
                    ),
                    ChoiceChip(
                      label: const Text('By quantity'),
                      selected: !byRevenue,
                      onSelected: (_) => setState(() => byRevenue = false),
                    ),
                  ],
                ),
                if (food.isEmpty) const Text('No itemised sales.'),
                for (var i = 0; i < food.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(food[i].key),
                    subtitle: Text(
                      '${report.foodQuantity[food[i].key] ?? 0} sold · ${foodTotal == 0 ? '0' : ((report.foodRevenue[food[i].key] ?? 0) * 100 / foodTotal).toStringAsFixed(1)}% share',
                    ),
                    trailing: Text(
                      byRevenue
                          ? money(food[i].value)
                          : '${food[i].value} sold',
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class HistoryPage extends StatefulWidget {
  final PosStore store;
  const HistoryPage(this.store, {super.key});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String status = 'ALL', from = '', to = '';
  @override
  Widget build(BuildContext context) {
    final list =
        widget.store.get('orders').where((o) {
          final date = dayString(
            restaurantTime(
              number(
                o['statusChangedAtMillis'] ??
                    (o['payment'] as Map?)?['paidAtMillis'] ??
                    o['createdAtMillis'],
              ),
            ),
          );
          return o['status'] != 'UNPAID' &&
              (status == 'ALL' || o['status'] == status) &&
              (from.isEmpty || date.compareTo(from) >= 0) &&
              (to.isEmpty || date.compareTo(to) <= 0);
        }).toList()..sort(
          (a, b) => number(b['statusChangedAtMillis'] ?? b['createdAtMillis'])
              .compareTo(
                number(a['statusChangedAtMillis'] ?? a['createdAtMillis']),
              ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading('Sales history', ''),
        Wrap(
          spacing: 6,
          children: [
            for (final s in ['ALL', 'PAID', 'CANCELLED', 'REFUNDED'])
              ChoiceChip(
                label: Text(s == 'ALL' ? 'All' : label(s)),
                selected: s == status,
                onSelected: (_) => setState(() => status = s),
              ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'From',
                  hintText: 'YYYY-MM-DD',
                ),
                onChanged: (v) => setState(() => from = v.trim()),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'To',
                  hintText: 'YYYY-MM-DD',
                ),
                onChanged: (v) => setState(() => to = v.trim()),
              ),
            ),
          ],
        ),
        Expanded(
          child: list.isEmpty
              ? const EmptyMessage(
                  Icons.history,
                  'No matching orders',
                  'Change the filter or date range.',
                )
              : ListView(
                  children: [
                    for (final o in list)
                      Card(
                        color: switch (o['status']) {
                          'PAID' => context.jpos.paidSurface,
                          'REFUNDED' => context.jpos.refundSurface,
                          _ => context.jpos.cancelledSurface,
                        },
                        child: ListTile(
                          leading: Icon(
                            o['status'] == 'PAID'
                                ? Icons.check_circle_outline
                                : Icons.cancel_outlined,
                          ),
                          title: Text(
                            'Order ${orderNo(o)} · ${label(o['status'] as String?)}',
                          ),
                          subtitle: Text(
                            '${saleLabel(o)} · ${dayString(restaurantTime(number(o['statusChangedAtMillis'] ?? o['createdAtMillis'])))}'
                            '${o['payment'] is Map ? ' · ${label((o['payment'] as Map)['method'] as String?)}' : ''}',
                          ),
                          trailing: Text(money(number(o['totalSen']))),
                          onTap: () => orderDetails(context, widget.store, o),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class HelpPage extends StatefulWidget {
  final PosStore store;
  const HelpPage(this.store, {super.key});
  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  String question = '', answer = '';
  String period = 'DAY';
  bool asking = false;

  Future<void> askAi({bool suggestion = false}) async {
    final prompt = suggestion
        ? 'Suggest one practical action based on these sales figures.'
        : question.trim();
    if (prompt.isEmpty) {
      notice(context, 'Enter a sales question first.');
      return;
    }
    setState(() => asking = true);
    try {
      final result = await askSalesAi(
        widget.store,
        prompt,
        period,
        reportRange(period, 0),
      );
      if (mounted) setState(() => answer = 'AI advice\n$result');
    } catch (e) {
      if (mounted) {
        notice(context, e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => asking = false);
    }
  }

  void askLocal([String? text]) {
    final q = (text ?? question).trim();
    if (q.isEmpty) {
      notice(context, 'Enter a sales question first.');
      return;
    }
    final store = widget.store;
    setState(() {
      question = q;
      answer =
          'Local answer\n${answerQuestion(q, store.get('orders'), expenses: store.get('expenses'), cashMovements: store.get('cashMovements'), cashSessions: store.get('cashSessions'), foods: store.get('foods'))}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final todayReport = SalesReport(
      store.get('orders'),
      store.get('expenses'),
      reportRange('DAY', 0),
    );
    final cash = cashSummaryJson(
      orders: store.get('orders'),
      expenses: store.get('expenses'),
      cashMovements: store.get('cashMovements'),
      session: store.get('cashSessions').where((s) => s['id'] == today()).firstOrNull,
      date: today(),
    );
    String suggestion = 'Record payments to see sales suggestions.';
    if (todayReport.payments > 0) {
      final top = todayReport.foodQuantity.entries.isEmpty
          ? null
          : todayReport.foodQuantity.entries.reduce(
              (a, b) => a.value >= b.value ? a : b,
            );
      suggestion = todayReport.refunds > 0
          ? 'Review today’s refunded orders for common reasons.'
          : cash.discrepancy != null && cash.discrepancy != 0
          ? 'Check today’s cash discrepancy of ${money(cash.discrepancy!)} with the cashier.'
          : top != null
          ? 'Consider highlighting ${top.key}, today’s most ordered food.'
          : 'Review today’s order types in Sales reports.';
    }
    const examples = [
      'How much did we earn this week?',
      'Compare today\'s sales with yesterday.',
      'Which lauk generated the most revenue?',
      'How much cash should be in the drawer?',
      'Which products are selling poorly?',
      'How much did we spend this month?',
      'Why did our sales decrease?',
      'What should we improve next week?',
    ];
    return ListView(
      children: [
        const Heading('Sales help', ''),
        Card(
          child: ListTile(
            leading: const Icon(Icons.lightbulb_outline),
            title: const Text('Suggested action'),
            subtitle: Text(suggestion),
          ),
        ),
        TextField(
          controller: TextEditingController(text: question),
          decoration: const InputDecoration(labelText: 'Ask about sales'),
          maxLength: 500,
          onChanged: (v) => question = v,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton(
              onPressed: () => askLocal(),
              child: const Text('Ask locally'),
            ),
            OutlinedButton(
              onPressed: asking ? null : () => askAi(),
              child: const Text('Ask AI'),
            ),
            OutlinedButton(
              onPressed: asking ? null : () => askAi(suggestion: true),
              child: const Text('Suggest action'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final q in examples)
              ActionChip(
                label: Text(q),
                onPressed: () => askLocal(q),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'AI sales advice',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const Text('Sends sales totals to Gemini. Set your Gemini API key in Settings. Local answers work offline.'),
        Wrap(
          spacing: 8,
          children: [
            for (final p in ['DAY', 'WEEK', 'MONTH'])
              ChoiceChip(
                label: Text('${p[0]}${p.substring(1).toLowerCase()}'),
                selected: period == p,
                onSelected: (_) => setState(() => period = p),
              ),
          ],
        ),
        if (answer.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(answer),
            ),
          ),
      ],
    );
  }
}
