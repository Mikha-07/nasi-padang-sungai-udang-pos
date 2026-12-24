import 'package:material_ui/material_ui.dart';

import 'pos_store.dart';
import 'sales_pages.dart';
import 'ui_common.dart';

class NewOrderPage extends StatefulWidget {
  final PosStore store;
  final String? tableId;
  final String channel;
  const NewOrderPage(
    this.store, {
    super.key,
    this.tableId,
    this.channel = 'TAKEAWAY',
  });
  @override
  State<NewOrderPage> createState() => _NewOrderPageState();
}

class _NewOrderPageState extends State<NewOrderPage> {
  late String channel = widget.tableId == null ? widget.channel : 'DINE_IN';
  String? tableId, partner, category;
  String search = '', other = '', description = '', quickAmount = '';
  String discount = '';
  bool quick = false, saving = false, popular = false;
  final quantities = <String, int>{};
  final charges = <Json>[];
  PosStore get store => widget.store;
  @override
  void initState() {
    super.initState();
    tableId = widget.tableId;
  }

  List<Json> get foods =>
      store.get('foods').where((f) => f['enabled'] != false).toList();
  int get linesTotal => foods.fold<int>(
    0,
    (sum, f) => sum + number(f['priceSen']) * (quantities[f['id']] ?? 0),
  );
  int get chargesTotal =>
      charges.fold<int>(0, (sum, c) => sum + number(c['amountSen']));
  int get discountSen {
    if (quick || discount.trim().isEmpty) return 0;
    return parseMoney(discount) ?? -1;
  }
  int get total {
    if (quick) return parseMoney(quickAmount) ?? 0;
    final d = discountSen;
    if (d < 0) return 0;
    final value = linesTotal + chargesTotal - d;
    return value < 0 ? 0 : value;
  }

  void changeQty(String id, int delta) {
    setState(() {
      final n = ((quantities[id] ?? 0) + delta).clamp(0, 999);
      if (n == 0) {
        quantities.remove(id);
      } else {
        quantities[id] = n;
      }
    });
  }

  Future<void> addCharge() async {
    String name = '', amount = '';
    final result = await showDialog<Json>(
      context: context,
      builder: (ctx) {
        String? error;
        return StatefulBuilder(
          builder: (ctx, set) => AlertDialog(
            title: const Text('Add extra charge'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  onChanged: (v) => name = v,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Charge name'),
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
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final value = parseMoney(amount);
                  if (name.trim().isEmpty || value == null) {
                    set(() => error = 'Enter a name and valid amount.');
                    return;
                  }
                  Navigator.pop(ctx, {
                    'description': name.trim(),
                    'amountSen': value,
                  });
                },
                child: const Text('Add'),
              ),
            ],
          ),
        );
      },
    );
    if (result != null && mounted) setState(() => charges.add(result));
  }

  Future<void> save() async {
    String? error;
    if (channel == 'DINE_IN' && tableId == null) error = 'Select a table.';
    if (channel == 'DELIVERY' &&
        (partner == null || (partner == 'OTHER' && other.trim().isEmpty))) {
      error = 'Choose a delivery platform.';
    }
    if (total <= 0 || total > 99999999 || (!quick && quantities.isEmpty)) {
      error = 'Choose food and a valid total.';
    }
    if (!quick && discount.trim().isNotEmpty && discountSen < 0) {
      error = 'Enter a valid discount, such as 2.00.';
    }
    if (!quick && discountSen > linesTotal + chargesTotal) {
      error = 'Discount is more than the order amount.';
    }
    if (error != null) {
      notice(context, error);
      return;
    }
    setState(() => saving = true);
    final lines = quick
        ? <Json>[]
        : [
            for (final f in foods)
              if (quantities.containsKey(f['id']))
                {
                  'foodItemId': f['id'],
                  'itemName': f['name'],
                  'quantity': quantities[f['id']],
                  'unitPriceSen': f['priceSen'],
                },
          ];
    try {
      final now = nowMs();
      final orderId = newId();
      await store.createOrder({
        'id': orderId,
        'tableId': channel == 'DINE_IN' ? tableId : null,
        'kind': quick ? 'QUICK_TOTAL' : 'ITEMISED',
        'status': 'UNPAID',
        'channel': channel,
        'deliveryPartner': channel == 'DELIVERY' ? partner : null,
        'deliveryOtherName': partner == 'OTHER' && channel == 'DELIVERY'
            ? other.trim()
            : null,
        'description': quick && description.trim().isNotEmpty
            ? description.trim()
            : null,
        'totalSen': total,
        'discountSen': quick ? 0 : discountSen,
        'createdAtMillis': now,
        'updatedAtMillis': now,
        'paperX': 0,
        'paperY': 0,
        'lines': lines,
        'charges': quick ? [] : charges,
        'payment': null,
      });
      if (!mounted) return;
      await takePayment(
        context,
        store,
        {'id': orderId, 'totalSen': total},
        cancelLabel: 'Pay later',
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        notice(context, 'Could not save the order: $e');
      }
    }
  }

  Widget setup() {
    final tables = store
        .get('tables')
        .where((t) => t['archived'] != true)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Order type', style: TextStyle(fontWeight: FontWeight.bold)),
        Wrap(
          spacing: 6,
          children: [
            for (final c in channels)
              ChoiceChip(
                label: Text(label(c)),
                selected: c == channel,
                onSelected: (_) => setState(() {
                  channel = c;
                  if (c != 'DINE_IN') tableId = null;
                }),
              ),
          ],
        ),
        if (channel == 'DINE_IN')
          DropdownButtonFormField<String>(
            initialValue: tables.any((t) => t['id'] == tableId)
                ? tableId
                : null,
            decoration: const InputDecoration(labelText: 'Table'),
            items: [
              for (final t in tables)
                DropdownMenuItem(
                  value: t['id'] as String,
                  child: Text('Table ${t['number']} · ${t['name']}'),
                ),
            ],
            onChanged: (v) => setState(() => tableId = v),
          ),
        if (channel == 'DELIVERY') ...[
          const SizedBox(height: 8),
          const Text('Delivery platform'),
          Wrap(
            spacing: 6,
            children: [
              for (final p in partners)
                ChoiceChip(
                  label: Text(label(p)),
                  selected: partner == p,
                  onSelected: (_) => setState(() => partner = p),
                ),
            ],
          ),
          if (partner == 'OTHER')
            TextField(
              onChanged: (v) => other = v,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Platform name'),
            ),
        ],
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Food items')),
            ButtonSegment(value: true, label: Text('Quick total')),
          ],
          selected: {quick},
          onSelectionChanged: (v) => setState(() => quick = v.first),
        ),
        if (quick) ...[
          TextField(
            onChanged: (v) => setState(() => quickAmount = v),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Total (RM)'),
          ),
          TextField(
            onChanged: (v) => description = v,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
            ),
          ),
        ],
      ],
    );
  }

  Widget foodPicker() {
    final cats = {
      for (final c in store.get('categories')) c['id']: c['name'].toString(),
    };
    final popularity = <String, int>{};
    for (final order in store.get('orders')) {
      if (!['PAID', 'UNPAID'].contains(order['status'])) continue;
      for (final line in rows(order['lines'])) {
        final id = line['foodItemId'];
        if (id is String) {
          popularity[id] = (popularity[id] ?? 0) + number(line['quantity']);
        }
      }
    }
    var visible =
        foods
            .where(
              (f) =>
                  (category == null || f['categoryId'] == category) &&
                  '${f['name']} ${cats[f['categoryId']] ?? ''}'
                      .toLowerCase()
                      .contains(search.toLowerCase().trim()),
            )
            .toList()
          ..sort(
            (a, b) => a['name'].toString().compareTo(b['name'].toString()),
          );
    if (popular) {
      visible = visible.where((f) => (popularity[f['id']] ?? 0) > 0).toList()
        ..sort(
          (a, b) =>
              (popularity[b['id']] ?? 0).compareTo(popularity[a['id']] ?? 0),
        );
      visible = visible.take(12).toList();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Find food or category',
          ),
          onChanged: (v) => setState(() {
            search = v;
            category = null;
            popular = false;
          }),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              if (popularity.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('Popular'),
                    selected: popular,
                    onSelected: (_) => setState(() {
                      popular = true;
                      category = null;
                    }),
                  ),
                ),
              for (final c in <MapEntry<dynamic, String>>[
                const MapEntry(null, 'All food'),
                ...cats.entries,
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(c.value),
                    selected: !popular && category == c.key,
                    onSelected: (_) => setState(() {
                      category = c.key as String?;
                      popular = false;
                    }),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No matching food.'),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = constraints.maxWidth < 480
                ? constraints.maxWidth
                : 220.0;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in visible)
                  SizedBox(
                    width: itemWidth,
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => changeQty(f['id'] as String, 1),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              FoodPhoto(encoded: f['photoBase64'] as String?),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      f['name'].toString(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      money(number(f['priceSen'])),
                                      style: TextStyle(
                                        color: Theme.of(context).colorScheme.primary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if ((quantities[f['id']] ?? 0) > 0)
                                      Text(
                                        'In order: ${quantities[f['id']]}',
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                              ),
                              IconButton.filledTonal(
                                tooltip: 'Add ${f['name']}',
                                onPressed: () => changeQty(f['id'] as String, 1),
                                icon: const Icon(Icons.add),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget cart() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Order summary',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
      if (!quick) ...[
        if (quantities.isEmpty) const Text('Tap food to add.'),
        for (final f in foods)
          if (quantities.containsKey(f['id']))
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${f['name']} · ${money(number(f['priceSen']) * quantities[f['id']]!)}',
                  ),
                ),
                IconButton(
                  tooltip: 'Remove one',
                  onPressed: () => changeQty(f['id'] as String, -1),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('${quantities[f['id']]}'),
                IconButton(
                  tooltip: 'Add one',
                  onPressed: () => changeQty(f['id'] as String, 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
        for (final c in charges)
          ListTile(
            title: Text(
              '${c['description']} · ${money(number(c['amountSen']))}',
            ),
            trailing: IconButton(
              tooltip: 'Remove charge',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => charges.remove(c)),
            ),
          ),
        TextButton.icon(
          onPressed: addCharge,
          icon: const Icon(Icons.add),
          label: const Text('Extra charge'),
        ),
        TextField(
          onChanged: (v) => setState(() => discount = v),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Discount (RM)'),
        ),
      ],
      const Divider(),
      Text(
        'Total  ${money(total)}',
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: saving ? null : save,
        icon: const Icon(Icons.payments),
        label: Text(saving ? 'Saving…' : 'Create & pay'),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New order')),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final side = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [setup(), const Divider(height: 28), cart()],
          );
          if (box.maxWidth >= 760 && !quick) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: foodPicker(),
                  ),
                ),
                SizedBox(
                  width: 340,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: side,
                  ),
                ),
              ],
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                setup(),
                if (!quick) ...[const SizedBox(height: 12), foodPicker()],
                const Divider(height: 28),
                cart(),
              ],
            ),
          );
        },
      ),
    ),
  );
}
