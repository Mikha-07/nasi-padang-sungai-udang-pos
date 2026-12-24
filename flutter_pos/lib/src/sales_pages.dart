import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'exchange.dart';
import 'pos_store.dart';
import 'ui_common.dart';

class _PaymentDialog extends StatefulWidget {
  final int total;
  final String cancelLabel;
  const _PaymentDialog({required this.total, this.cancelLabel = 'Back'});
  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  String method = 'CASH';
  int? receivedSen;

  void enterKey(String key) {
    setState(() {
      final current = (receivedSen ?? 0).toString();
      if (key == '⌫') {
        final next = current.length <= 1 ? '0' : current.substring(0, current.length - 1);
        receivedSen = int.tryParse(next);
      } else {
        final next = key == '00' ? '${current}00' : '${current}$key';
        // Keep the amount within a sensible range and avoid integer overflow.
        if (next.length <= 9) receivedSen = int.tryParse(next);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.total;
    final received = receivedSen;
    final change = received == null ? null : received - total;
    final canPay = method != 'CASH' || (received != null && received >= total);
    final quickAmounts = <int>{
      total, 1000, 2000, 5000, 10000, 20000, 50000, 100000,
    }.where((v) => v >= total).take(4).toList();
    final theme = Theme.of(context);

    Widget cashSummary() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Cash received', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            border: Border.all(
              color: change != null && change >= 0
                  ? context.jpos.available
                  : theme.colorScheme.outline,
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Text('RM ', style: theme.textTheme.titleLarge),
              Expanded(
                child: Text(
                  received == null ? '0.00' : (received / 100).toStringAsFixed(2),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final amount in quickAmounts)
              OutlinedButton(
                onPressed: () => setState(() => receivedSen = amount),
                child: Text(money(amount)),
              ),
            OutlinedButton(
              onPressed: () => setState(() => receivedSen = null),
              child: const Text('Clear'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: context.jpos.tintCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.jpos.tintBorder),
          ),
          child: change == null || change < 0
              ? Text(
                  change == null
                      ? 'Enter the cash amount using the keypad.'
                      : 'Still short by ${money(-(change ?? 0))}.',
                  style: theme.textTheme.bodyLarge,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('CHANGE TO RETURN', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Text(
                      money(change ?? 0),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.jpos.cashIn,
                      ),
                    ),
                    Text(
                      '${money(received)} − ${money(total)} = ${money(change ?? 0)}',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
        ),
      ],
    );

    Widget numericKeypad() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Numeric keypad', style: theme.textTheme.titleLarge),
            TextButton(
              onPressed: () => setState(() => receivedSen = null),
              child: const Text('Clear'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.45,
          children: [
            for (final key in ['1','2','3','4','5','6','7','8','9','00','0','⌫'])
              key == '⌫'
                  ? OutlinedButton(
                      onPressed: () => enterKey(key),
                      child: const Icon(Icons.backspace_outlined, size: 25),
                    )
                  : FilledButton.tonal(
                      onPressed: () => enterKey(key),
                      style: FilledButton.styleFrom(
                        textStyle: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(key),
                    ),
          ],
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Take payment'),
        leading: IconButton(
          tooltip: widget.cancelLabel,
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back),
        ),      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 680;
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'AMOUNT DUE',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          letterSpacing: 1.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        money(total),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text('Payment method', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          for (final m in paymentTypes)
                            ChoiceChip(
                              avatar: Icon(
                                m == 'CASH' ? Icons.payments_outlined :
                                m == 'QR' ? Icons.qr_code_2 :
                                Icons.credit_card,
                              ),
                              label: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                                child: Text(label(m)),
                              ),
                              selected: method == m,
                              onSelected: (_) => setState(() => method = m),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (method == 'CASH')
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: cashSummary()),
                              const SizedBox(width: 20),
                              Expanded(flex: 2, child: numericKeypad()),
                            ],
                          )
                        else ...[
                          cashSummary(),
                          const SizedBox(height: 18),
                          numericKeypad(),
                        ]
                      else
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: context.jpos.tintCard,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            'Confirm that the customer has completed the ${label(method)} payment before continuing.',
                            style: theme.textTheme.bodyLarge,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(60),
                          textStyle: theme.textTheme.titleLarge,
                        ),
                        onPressed: canPay
                            ? () => Navigator.pop(context, {
                                'method': method,
                                'amountReceivedSen': method == 'CASH' ? received : null,
                              })
                            : null,
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('Confirm payment'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: Text(widget.cancelLabel),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> takePayment(
  BuildContext context,
  PosStore store,
  Json order, {
  String cancelLabel = 'Back',
}) async {
  final total = number(order['totalSen']);
  final choice = await Navigator.of(context).push<Json>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _PaymentDialog(total: total, cancelLabel: cancelLabel),
    ),
  );
  if (choice == null || !context.mounted) return false;
  var paid = false;
  await attempt(context, () async {
    await store.recordPayment(
      order['id'] as String,
      choice['method'] as String,
      amountReceivedSen: choice['amountReceivedSen'] as int?,
    );
    paid = true;
  });
  return paid;
}

Future<void> orderDetails(
  BuildContext context,
  PosStore store,
  Json order,
) async {
  if (!context.mounted) return;
  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Order ${orderNo(order)}'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${saleLabel(order)} · ${label(order['status'] as String?)}',
              ),
              if (order['tableId'] != null)
                Text(
                  'Table ${store.get('tables').where((t) => t['id'] == order['tableId']).firstOrNull?['number'] ?? '—'}',
                ),
              const Divider(),
              for (final l in rows(order['lines']))
                Text(
                  '${l['quantity']} × ${l['itemName']} · ${money(number(l['quantity']) * number(l['unitPriceSen']))}',
                ),
              for (final c in rows(order['charges']))
                Text('${c['description']} · ${money(number(c['amountSen']))}'),
              if (number(order['discountSen']) > 0)
                Text('Discount · -${money(number(order['discountSen']))}'),
              if (order['description'] != null)
                Text(order['description'].toString()),
              if (order['payment'] is Map) ...[
                Text(                  'Paid by ${label((order['payment'] as Map)['method'] as String?)}',
                ),
                if ((order['payment'] as Map)['method'] == 'CASH')
                  Text(
                    'Calculation: ${money(number((order['payment'] as Map)['amountReceivedSen'] ?? (order['payment'] as Map)['amountSen']))} − ${money(number(order['totalSen']))} = ${money(number((order['payment'] as Map)['changeSen']))}',
                    style: TextStyle(
                      color: context.jpos.cashIn,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
              if (order['statusReason'] != null)
                Text('Reason: ${order['statusReason']}'),
              const SizedBox(height: 12),
              Text(
                'Total  ${money(number(order['totalSen']))}',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
        if (order['status'] == 'UNPAID') ...[
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, 'move'),
            icon: const Icon(Icons.table_restaurant),
            label: const Text('Change table / type'),
          ),
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Cancel order'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, 'pay'),
            icon: const Icon(Icons.payments),
            label: const Text('Record payment'),
          ),
        ],
        if (order['status'] == 'PAID' || order['status'] == 'REFUNDED') ...[
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, 'print'),
            icon: const Icon(Icons.print),
            label: const Text('Print slip'),
          ),
          if (order['status'] == 'PAID')
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'refund'),
              child: const Text('Record refund'),
            ),
        ],
      ],
    ),
  );
  if (!context.mounted || action == null) return;
  if (action == 'move') {
    await moveOrder(context, store, order);
    return;
  }
  if (action == 'cancel' || action == 'refund') {
    final reason = await reasonDialog(
      context,
      action == 'cancel' ? 'Cancel unpaid order' : 'Record full refund',
      action == 'cancel' ? 'Cancel order' : 'Refund',
    );
    if (reason == null || !context.mounted) return;
    await attempt(context, () async {
      await store.patchOrder(
        order['id'] as String,
        action == 'cancel' ? 'UNPAID' : 'PAID',
        {
          'status': action == 'cancel' ? 'CANCELLED' : 'REFUNDED',
          'statusReason': reason,
          'statusChangedAtMillis': nowMs(),
        },
      );
    });
  }
  if (action == 'print' && context.mounted) {
    await attempt(context, () => printOrderSlip(order));
    return;
  }
  if (action == 'pay' && context.mounted) {
    await takePayment(context, store, order);
  }
}

Future<void> moveOrder(BuildContext context, PosStore store, Json order) async {
  String channel = order['channel'] as String? ?? 'TAKEAWAY';
  String? table = order['tableId'] as String?,
      partner = order['deliveryPartner'] as String?;
  String other = order['deliveryOtherName'] as String? ?? '', error = '';
  final tables = store
      .get('tables')
      .where((t) => t['archived'] != true)
      .toList();
  final result = await showDialog<Json>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Change table or order type'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: channel,
                decoration: const InputDecoration(labelText: 'Order type'),
                items: [
                  for (final c in channels)
                    DropdownMenuItem(value: c, child: Text(label(c))),
                ],
                onChanged: (v) => set(() => channel = v!),
              ),
              if (channel == 'DINE_IN')
                DropdownButtonFormField<String>(
                  initialValue: tables.any((t) => t['id'] == table)
                      ? table
                      : null,
                  decoration: const InputDecoration(labelText: 'Table'),
                  items: [
                    for (final t in tables)
                      DropdownMenuItem(
                        value: t['id'] as String,
                        child: Text('Table ${t['number']} · ${t['name']}'),
                      ),
                  ],
                  onChanged: (v) => set(() => table = v),
                ),
              if (channel == 'DELIVERY') ...[
                DropdownButtonFormField<String>(
                  initialValue: partner,
                  decoration: const InputDecoration(labelText: 'Platform'),
                  items: [
                    for (final p in partners)
                      DropdownMenuItem(value: p, child: Text(label(p))),
                  ],
                  onChanged: (v) => set(() => partner = v),
                ),
                if (partner == 'OTHER')
                  TextFormField(
                    initialValue: other,
                    onChanged: (v) => other = v,
                    decoration: const InputDecoration(
                      labelText: 'Platform name',
                    ),
                  ),
              ],
              if (error.isNotEmpty)
                Text(error, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if ((channel == 'DINE_IN' &&
                      !tables.any((t) => t['id'] == table)) ||
                  (channel == 'DELIVERY' &&
                      (partner == null ||
                          (partner == 'OTHER' && other.trim().isEmpty)))) {
                set(() => error = 'Choose the table or delivery platform.');
                return;
              }
              Navigator.pop(ctx, {
                'channel': channel,
                'tableId': channel == 'DINE_IN' ? table : null,
                'deliveryPartner': channel == 'DELIVERY' ? partner : null,
                'deliveryOtherName': channel == 'DELIVERY' && partner == 'OTHER'
                    ? other.trim()
                    : null,              });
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
      () => store.patchOrder(order['id'] as String, 'UNPAID', result),
    );
  }
}

class SlipBoard extends StatefulWidget {
  final PosStore store;
  final void Function({String? table, String channel}) newOrder;
  const SlipBoard(this.store, {super.key, required this.newOrder});
  @override
  State<SlipBoard> createState() => _SlipBoardState();
}

class _SlipBoardState extends State<SlipBoard> {
  final dragging = <String, Offset>{};
  @override
  Widget build(BuildContext context) {
    final orders =
        widget.store
            .get('orders')
            .where((o) => o['status'] == 'UNPAID')
            .toList()
          ..sort(
            (a, b) =>
                number(a['createdAtMillis'])
                    .compareTo(number(b['createdAtMillis'])),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(
          'Order slips',
          '${orders.length} open ${orders.length == 1 ? 'order' : 'orders'}',
          action: FilledButton.icon(
            onPressed: () => widget.newOrder(),
            icon: const Icon(Icons.add),
            label: const Text('New order'),
          ),
        ),
        Expanded(
          child: orders.isEmpty
              ? EmptyMessage(
                  Icons.receipt_long,
                  'No open orders',
                  'Create an order to start.',
                  action: FilledButton.icon(
                    onPressed: () => widget.newOrder(),
                    icon: const Icon(Icons.add),
                    label: const Text('Create order'),
                  ),
                )
              : LayoutBuilder(
                  builder: (ctx, box) {
                    const w = 228.0, h = 300.0, gap = 16.0;
                    final cols = max(
                      1,
                      ((box.maxWidth - 12) / (w + gap)).floor(),
                    );
                    final positions = <String, Offset>{};
                    for (var i = 0; i < orders.length; i++) {
                      final o = orders[i], id = o['id'] as String;
                      final x = (o['paperX'] as num? ?? 0).toDouble(),
                          y = (o['paperY'] as num? ?? 0).toDouble();
                      positions[id] =
                          dragging[id] ??
                          (x > 0 || y > 0
                              ? Offset(x, y)
                              : Offset(
                                  12 + (i % cols) * (w + gap),
                                  12 + (i ~/ cols) * (h + gap),
                                ));
                    }
                    final width = max(
                      box.maxWidth,
                      positions.values.fold<double>(
                        0,
                        (n, p) => max(n, p.dx + w + 12),
                      ),
                    );
                    final height = max(
                      box.maxHeight,
                      positions.values.fold<double>(
                        0,
                        (n, p) => max(n, p.dy + h + 12),
                      ),
                    );
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: ColoredBox(
                        color: context.jpos.slipBoard,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SingleChildScrollView(
                            child: SizedBox(
                              width: width,
                              height: height,
                              child: Stack(
                                children: [
                                  for (final o in orders)
                                    Positioned(
                                      left: positions[o['id']]!.dx,
                                      top: positions[o['id']]!.dy,
                                      width: w,
                                      height: h,
                                      child: Card(
                                        color: context.jpos.slipPaper,
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(
                                          children: [
                                            GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onPanUpdate: (d) => setState(() {
                                                final id = o['id'] as String,
                                                    pos =
                                                        dragging[id] ??
                                                        positions[id]!;
                                                dragging[id] = Offset(
                                                  (pos.dx + d.delta.dx)
                                                      .clamp(
                                                        12.0,
                                                        width - w - 12,
                                                      )
                                                      .toDouble(),
                                                  (pos.dy + d.delta.dy)
                                                      .clamp(
                                                        12.0,
                                                        height - h - 12,
                                                      )
                                                      .toDouble(),
                                                );
                                              }),
                                              onPanEnd: (_) {
                                                final id = o['id'] as String,
                                                    pos = dragging.remove(id);
                                                if (pos != null) {
                                                  setState(() {});
                                                  attempt(
                                                    context,
                                                    () =>
                                                        widget.store.patchOrder(
                                                          id,
                                                          'UNPAID',
                                                          {
                                                            'paperX': pos.dx,
                                                            'paperY': pos.dy,
                                                          },
                                                        ),
                                                  );
                                                }
                                              },
                                              child: Container(
                                                color: context.jpos.slipHeader,
                                                padding: const EdgeInsets.all(
                                                  12,
                                                ),
                                                child: Row(
                                                  children: [
                                                    const Icon(
                                                      Icons.drag_indicator,
                                                      size: 18,
                                                    ),
                                                    Expanded(
                                                      child: Text(
                                                        'Order ${orderNo(o)}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontWeight:                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: InkWell(
                                                onTap: () => orderDetails(
                                                  context,
                                                  widget.store,
                                                  o,
                                                ),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(
                                                    12,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        saleLabel(o),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: Theme.of(
                                                            ctx,
                                                          ).colorScheme.primary,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                      if (o['tableId'] != null)
                                                        Text(
                                                          'Table ${widget.store.get('tables').where((t) => t['id'] == o['tableId']).firstOrNull?['number'] ?? '—'}',
                                                        ),
                                                      const Divider(),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            for (final l
                                                                in rows(
                                                                  o['lines'],
                                                                ).take(4))
                                                              Text(
                                                                '${l['quantity']} × ${l['itemName']}',
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                              ),
                                                            if (rows(o['lines'])
                                                                .isEmpty)
                                                              Text(
                                                                o['description']
                                                                        as String? ??
                                                                    'Quick total',
                                                              ),
                                                          ],
                                                        ),
                                                      ),
                                                      Text(
                                                        money(
                                                          number(o['totalSen']),
                                                        ),
                                                        style: Theme.of(ctx)
                                                            .textTheme
                                                            .titleLarge,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

Future<void> editTable(
  BuildContext context,
  PosStore store, [
  Json? table,
]) async {
  String numberText = table?['number']?.toString() ?? '',
      name = table?['name']?.toString() ?? '';
  String error = '';
  final result = await showDialog<Json>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(table == null ? 'Add table' : 'Edit table'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: numberText,
              onChanged: (v) => numberText = v,
              maxLength: 20,
              decoration: const InputDecoration(labelText: 'Table number'),
            ),
            TextFormField(
              initialValue: name,
              onChanged: (v) => name = v,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Name (optional)'),
            ),
            if (error.isNotEmpty)
              Text(error, style: const TextStyle(color: Colors.red)),
          ],
        ),
        actions: [
          if (table != null)
            TextButton.icon(
              onPressed: () => Navigator.pop(ctx, {'archive': true}),
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Archive'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final n = numberText.trim();
              if (n.isEmpty ||
                  store
                      .get('tables')
                      .any(
                        (t) =>
                            t['id'] != table?['id'] &&
                            t['archived'] != true &&
                            t['number'].toString().toLowerCase() ==
                                n.toLowerCase(),
                      )) {
                set(() => error = 'Enter a unique table number.');
                return;
              }
              Navigator.pop(ctx, {
                ...?table,
                'id': table?['id'] ?? newId(),
                'number': n,
                'name': name.trim().isEmpty ? 'Table $n' : name.trim(),
                'archived': false,
                'updatedAtMillis': nowMs(),
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    if (result['archive'] == true && table != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(