import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'analytics.dart';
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
  bool graph = false, expenses = false, revenue = false;
  @override
  Widget build(BuildContext context) {
    final range = reportRange(period, offset),
        orders = widget.store.get('orders');
    final report = SalesReport(orders, widget.store.get('expenses'), range);
    final previous = SalesReport(orders, [], reportRange(period, offset - 1));
    final food =
        (revenue ? report.foodRevenue : report.foodQuantity).entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    Widget breakdown(String title, Map<String, int> values) => Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            if (values.isEmpty) const Text('No entries in this period.'),
            for (final e in values.entries)
              Row(
                children: [
                  Expanded(child: Text(e.key)),
                  Text(money(e.value)),
                ],
              ),
          ],
        ),
      ),
    );
    return ListView(
      children: [
        Heading(
          'Sales reports',
          'Review payments, refunds and recorded spending.',
          action: IconButton(
            tooltip: 'Data exchange',
            onPressed: widget.exchange,
            icon: const Icon(Icons.sync),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final p in ['DAY', 'WEEK', 'MONTH'])
              ChoiceChip(
                label: Text('${p[0]}${p.substring(1).toLowerCase()}'),
                selected: period == p,
                onSelected: (_) => setState(() {
                  period = p;
                  offset = 0;
                }),
              ),
            FilledButton.icon(
              onPressed: () => attempt(
                context,
                () => printReport(report, range, expenses, graph),
              ),
              icon: const Icon(Icons.print),
              label: const Text('Print report'),
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous period',
              onPressed: () => setState(() => offset--),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(child: Text(range.caption, textAlign: TextAlign.center)),
            IconButton(
              tooltip: 'Next period',
              onPressed: offset < 0 ? () => setState(() => offset++) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sales summary',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text('Gross sales  ${money(report.gross)}'),
                const Text('Payments received in this period.'),
                Text('Refunds  ${money(report.refunds)}'),
                const Text('Refunds count on the day they are issued.'),
                Text(
                  'Net sales  ${money(report.net)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Text('Gross sales less refunds.'),
                Text(
                  '${report.payments} payments · Average ${money(report.average)}',
                ),
                Text(
                  'Previous period net ${money(previous.net)} · Change ${money(report.net - previous.net)}',
                ),
              ],
            ),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.bar_chart),
          title: const Text('Show sales graph'),
          value: graph,
          onChanged: (v) => setState(() => graph = v),
        ),
        if (graph)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    period == 'DAY'
                        ? 'Gross sales by hour'
                        : 'Gross sales by day',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (report.graph.isEmpty)
                    const Text('No payments in this period.'),
                  for (final e
                      in (report.graph.entries.toList()
                        ..sort((a, b) => a.key.compareTo(b.key)))) ...[
                    Text('${e.key} · ${money(e.value)}'),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: LinearProgressIndicator(
                        value:
                            e.value / max(1, report.graph.values.reduce(max)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        breakdown('Sales by order type', report.byChannel),
        breakdown('Sales by payment method', report.byMethod),
        SwitchListTile(
          secondary: const Icon(Icons.account_balance_wallet),
          title: const Text('Include Money out'),
          value: expenses,
          onChanged: (v) => setState(() => expenses = v),
        ),
        if (expenses) ...[
          breakdown('Recorded expenses', report.byExpense),
          Text('Money out ${money(report.expenses)}'),
          Text(
            'Net sales less recorded expenses: ${money(report.net - report.expenses)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text('Only expenses entered in Money out are included.'),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('By quantity'),
              selected: !revenue,
              onSelected: (_) => setState(() => revenue = false),
            ),
            ChoiceChip(
              label: const Text('By revenue'),
              selected: revenue,
              onSelected: (_) => setState(() => revenue = true),
            ),
          ],
        ),
        Text(
          'Food sold before refunds',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (food.isEmpty) const Text('No itemised sales in this period.'),
        for (final e in food)
          ListTile(
            title: Text(e.key),
            trailing: Text(revenue ? money(e.value) : '${e.value} portions'),
          ),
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
        const Heading('Sales history', 'Paid, cancelled and refunded orders.'),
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
                decoration: const InputDecoration(labelText: 'From YYYY-MM-DD'),
                onChanged: (v) => setState(() => from = v.trim()),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                decoration: const InputDecoration(labelText: 'To YYYY-MM-DD'),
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
                          'PAID' => const Color(0xffe0f1e3),
                          'REFUNDED' => const Color(0xffffe1d8),
                          _ => const Color(0xffe6e8ec),
                        },
                        child: ListTile(
                          leading: Icon(
                            o['status'] == 'PAID'
                                ? Icons.check_circle_outline
                                : Icons.cancel_outlined,
                          ),
                          title: Text(
                            'Order ${ref(o)} · ${label(o['status'] as String?)}',
                          ),
                          subtitle: Text(
                            '${saleLabel(o)} · ${dayString(restaurantTime(number(o['statusChangedAtMillis'] ?? o['createdAtMillis'])))}',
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

  @override
  Widget build(BuildContext context) {
    final todayReport = SalesReport(
      widget.store.get('orders'),
      [],
      reportRange('DAY', 0),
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
          : top != null
          ? 'Consider highlighting ${top.key}, today’s most ordered food.'
          : 'Review today’s order types in Sales reports.';
    }
    return ListView(
      children: [
        const Heading(
          'Sales help',
          'Get local answers or ask the optional AI service for sales advice.',
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.lightbulb_outline),
            title: const Text('Suggested action'),
            subtitle: Text(suggestion),
          ),
        ),
        TextField(
          decoration: const InputDecoration(labelText: 'Ask about sales'),
          maxLength: 500,
          onChanged: (v) => question = v,
        ),
        OutlinedButton(
          onPressed: asking
              ? null
              : () => setState(
                  () => answer =
                      'Local answer\n${answerQuestion(question, widget.store.get('orders'))}',
                ),
          child: const Text('Ask locally'),
        ),
        const SizedBox(height: 12),
        Text('AI sales advice', style: Theme.of(context).textTheme.titleLarge),
        const Text(
          'AI requests send your question and sales summaries to the configured service and OpenAI. Avoid personal information. API charges may apply.',
        ),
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
        Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: asking ? null : () => askAi(),
              icon: const Icon(Icons.auto_awesome),
              label: Text(asking ? 'Asking AI…' : 'Ask AI'),
            ),
            OutlinedButton(
              onPressed: asking ? null : () => askAi(suggestion: true),
              child: const Text('Ask AI for an action'),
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
