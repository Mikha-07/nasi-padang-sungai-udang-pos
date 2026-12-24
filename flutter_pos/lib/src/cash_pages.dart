import 'package:material_ui/material_ui.dart';

import 'analytics.dart';
import 'app_theme.dart';
import 'pos_store.dart';
import 'ui_common.dart';

int? _parseCash(String text, {bool allowZero = false}) {
  final s = text.trim();
  if (!RegExp(r'^\d{1,6}(\.\d{1,2})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final value =
      int.parse(parts[0]) * 100 +
      (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
  if (value > 99999999) return null;
  if (value == 0 && !allowZero) return null;
  return value;
}

String _shiftDate(String date, int days) {
  final d = DateTime.parse(date);
  return dayString(d.add(Duration(days: days)));
}

Future<void> _editOpening(
  BuildContext context,
  PosStore store,
  String date,
  int current,
) async {
  String amount = current == 0 ? '' : (current / 100).toStringAsFixed(2);
  String? error;
  final value = await showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text('Opening cash · $date'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: TextEditingController(text: amount),
              onChanged: (v) => amount = v,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Opening cash (RM)',
                errorText: error,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = _parseCash(amount, allowZero: true);
              if (parsed == null) {
                set(() => error = 'Enter a valid amount, such as 200.00.');
                return;
              }
              Navigator.pop(ctx, parsed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (value != null && context.mounted) {
    await attempt(context, () => store.setOpeningCash(date, value));
  }
}

Future<void> _enterCount(
  BuildContext context,
  PosStore store,
  String date,
  int? current,
  bool alreadyClosed,
) async {
  String amount = current == null ? '' : (current / 100).toStringAsFixed(2);
  String note = '';
  bool closeDay = !alreadyClosed;
  String? error;
  final result = await showDialog<Json>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text('Counted cash · $date'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: TextEditingController(text: amount),
              onChanged: (v) => amount = v,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Actual counted cash (RM)',
                errorText: error,
              ),
            ),
            TextField(
              onChanged: (v) => note = v,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Close the day'),
              value: closeDay,
              onChanged: (v) => set(() => closeDay = v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = _parseCash(amount, allowZero: true);
              if (parsed == null) {
                set(() => error = 'Enter a valid amount, such as 2150.00.');
                return;
              }
              Navigator.pop(ctx, {
                'amount': parsed,
                'note': note.trim(),
                'close': closeDay,
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    await attempt(
      context,
      () => store.saveCashCount(
        date,
        result['amount'] as int,
        closeDay: result['close'] as bool,
        note: result['note'] as String,
      ),
    );
  }
}

Future<void> _addCashMovement(
  BuildContext context,
  PosStore store,
  String date, {
  required bool cashIn,
}) async {
  final options = cashIn ? cashInTypes : cashOutTypes;
  String category = options.first;
  String amount = '';
  String entryDate = date;
  String note = '';
  String? error;
  final result = await showDialog<Json>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(cashIn ? 'Cash In' : 'Cash Out'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final c in options)
                      DropdownMenuItem(value: c, child: Text(label(c))),
                  ],
                  onChanged: (v) => set(() => category = v!),
                ),
                TextField(
                  onChanged: (v) => amount = v,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Amount (RM)',
                    errorText: error,
                  ),
                ),
                TextFormField(
                  initialValue: entryDate,
                  onChanged: (v) => entryDate = v,
                  decoration: const InputDecoration(
                    labelText: 'Date',
                    hintText: 'YYYY-MM-DD',
                  ),
                ),
                TextField(
                  onChanged: (v) => note = v,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Note (optional)'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = parseMoney(amount);
              final parsed = DateTime.tryParse(entryDate);
              if (value == null ||
                  parsed == null ||
                  dayString(parsed) != entryDate) {
                set(() => error = 'Enter a valid amount and date.');
                return;
              }
              Navigator.pop(ctx, {
                'direction': cashIn ? 'IN' : 'OUT',
                'category': category,
                'amountSen': value,
                'date': entryDate,
                'note': note.trim(),
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    await attempt(context, () => store.saveCashMovement(result));
  }
}

class CashManagementPage extends StatefulWidget {
  final PosStore store;
  const CashManagementPage(this.store, {super.key});
  @override
  State<CashManagementPage> createState() => _CashManagementPageState();
}

class _CashManagementPageState extends State<CashManagementPage> {
  String date = today();

  Future<void> voidMovement(Json m) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Void this entry?'),
        content: const Text('It stays in the audit log and stops counting.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Void'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await attempt(context, () => widget.store.voidCashMovement(m['id'] as String));
    }
  }

  Future<void> voidLegacyExpense(Json e) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Void this expense?'),
        content: const Text('It stays in the audit log and stops counting.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Void'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await attempt(context, () async {
        await widget.store.save('expenses', {
          ...e,
          'voided': true,
          'updatedAtMillis': nowMs(),
        });
        await widget.store.audit(
          'EXPENSE_VOIDED',
          'Expense ${money(number(e['amountSen']))} on ${e['date']} was voided.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final session = store.get('cashSessions').where((s) => s['id'] == date).firstOrNull;
    final cash = cashSummaryJson(
      orders: store.get('orders'),
      expenses: store.get('expenses'),
      cashMovements: store.get('cashMovements'),
      session: session,
      date: date,
    );
    final movements = store
        .get('cashMovements')
        .where((m) => m['date'] == date)
        .toList()
      ..sort(
        (a, b) => number(b['createdAtMillis']).compareTo(
          number(a['createdAtMillis']),
        ),
      );
    final legacy = store
        .get('expenses')
        .where((e) => e['date'] == date)
        .toList()
      ..sort(
        (a, b) => number(b['updatedAtMillis']).compareTo(
          number(a['updatedAtMillis']),
        ),
      );
    Widget line(String title, String amount, {bool bold = false}) => Padding(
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
              amount,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
    return ListView(
      children: [
        Heading(
          'Cash management',
          '',
          action: Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _addCashMovement(context, store, date, cashIn: true),
                icon: const Icon(Icons.add),
                label: const Text('Cash In'),
              ),
              OutlinedButton.icon(
                onPressed: () => _addCashMovement(context, store, date, cashIn: false),
                icon: const Icon(Icons.remove),
                label: const Text('Cash Out'),
              ),
            ],
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous day',
                      onPressed: () => setState(() => date = _shiftDate(date, -1)),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            date,
                            style: Theme.of(context).textTheme.titleLarge,
                            textAlign: TextAlign.center,
                          ),
                          Text(
                            cash.closed ? 'Closed' : 'Open',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next day',
                      onPressed: date.compareTo(today()) >= 0
                          ? null
                          : () => setState(() => date = _shiftDate(date, 1)),
                      icon: const Icon(Icons.chevron_right),
                    ),
                    TextButton(
                      onPressed: () => setState(() => date = today()),
                      child: const Text('Today'),
                    ),
                  ],
                ),
                const Divider(),
                line('Opening cash', money(cash.opening)),
                line('Cash sales', money(cash.cashSales)),
                line('Other Cash In', money(cash.otherCashIn)),
                line('Total Cash In', money(cash.totalCashIn), bold: true),
                line('Cash refunds', money(cash.cashRefunds)),
                line('Cash Out', money(cash.cashOut)),
                line('Total Cash Out', money(cash.totalCashOut), bold: true),
                const Divider(),
                line(
                  'Expected cash in drawer',
                  money(cash.expected),
                  bold: true,
                ),
                line(
                  'Counted cash',
                  cash.counted == null ? '—' : money(cash.counted!),
                ),
                line(
                  'Discrepancy',
                  cash.discrepancy == null
                      ? '—'
                      : money(cash.discrepancy!),
                  bold: true,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _editOpening(context, store, date, cash.opening),
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: Text(cash.opening == 0 ? 'Set opening cash' : 'Edit opening cash'),
                    ),
                    FilledButton.icon(
                      onPressed: () => _enterCount(
                        context,
                        store,
                        date,
                        cash.counted,
                        cash.closed,
                      ),
                      icon: const Icon(Icons.calculate_outlined),
                      label: Text(cash.counted == null ? 'Enter counted cash' : 'Update counted cash'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('Cash movements', style: Theme.of(context).textTheme.titleLarge),
        if (movements.isEmpty && legacy.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No manual entries.'),
          ),
        for (final m in movements)
          Card(
            color: m['voided'] == true ? context.jpos.disabledSurface : null,
            child: ListTile(
              leading: Icon(
                m['direction'] == 'IN'
                    ? Icons.arrow_downward
                    : Icons.arrow_upward,
                color: m['direction'] == 'IN'
                    ? context.jpos.cashIn
                    : context.jpos.cashOut,
              ),
              title: Text(
                '${label(m['direction'] == 'IN' ? 'CASH_IN' : 'CASH_OUT')} · ${label(m['category'] as String?)}',
              ),
              subtitle: Text(
                '${money(number(m['amountSen']))}${m['note'].toString().isEmpty ? '' : ' · ${m['note']}'}',
              ),
              trailing: m['voided'] == true
                  ? const Text('Voided')
                  : TextButton(
                      onPressed: () => voidMovement(m),
                      child: const Text('Void'),
                    ),
            ),
          ),
        for (final e in legacy)
          Card(
            color: e['voided'] == true ? context.jpos.disabledSurface : null,
            child: ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text('Cash Out · ${label(e['category'] as String?)}'),
              subtitle: Text(
                '${money(number(e['amountSen']))}${e['note'].toString().isEmpty ? '' : ' · ${e['note']}'}',
              ),
              trailing: e['voided'] == true
                  ? const Text('Voided')
                  : TextButton(
                      onPressed: () => voidLegacyExpense(e),
                      child: const Text('Void'),
                    ),
            ),
          ),
      ],
    );
  }
}
