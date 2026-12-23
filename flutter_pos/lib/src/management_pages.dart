import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'pos_store.dart';
import 'ui_common.dart';

Future<void> editCategory(
  BuildContext context,
  PosStore store, [
  Json? item,
]) async {
  String name = item?['name']?.toString() ?? '', error = '';
  final result = await showDialog<Json>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(item == null ? 'Add category' : 'Edit category'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: name,
              onChanged: (v) => name = v,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Category name'),
            ),
            if (error.isNotEmpty)
              Text(error, style: const TextStyle(color: Colors.red)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (name.trim().isEmpty ||
                  store
                      .get('categories')
                      .any(
                        (c) =>
                            c['id'] != item?['id'] &&
                            c['name'].toString().toLowerCase() ==
                                name.trim().toLowerCase(),
                      )) {
                set(() => error = 'Enter a unique category name.');
                return;
              }
              Navigator.pop(ctx, {
                'id': item?['id'] ?? newId(),
                'name': name.trim(),
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    await attempt(context, () => store.save('categories', result));
  }
}

Future<void> editFood(
  BuildContext context,
  PosStore store, [
  Json? food,
]) async {
  final cats = store.get('categories');
  if (cats.isEmpty) {
    notice(context, 'Add a category first.');
    return;
  }
  String name = food?['name']?.toString() ?? '',
      price = food == null
          ? ''
          : (number(food['priceSen']) / 100).toStringAsFixed(2);
  String category =
      food?['categoryId'] as String? ?? cats.first['id'] as String;
  String? photo = food?['photoBase64'] as String?;
  bool enabled = food?['enabled'] != false;
  String error = '';
  final result = await showDialog<Json>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(food == null ? 'Add food' : 'Edit food'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  onChanged: (v) => name = v,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Food name'),
                ),
                TextFormField(
                  initialValue: price,
                  onChanged: (v) => price = v,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Price (RM)'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final c in cats)
                      DropdownMenuItem(
                        value: c['id'] as String,
                        child: Text(c['name'].toString()),
                      ),
                  ],
                  onChanged: (v) => category = v!,
                ),
                SwitchListTile(
                  title: const Text('Available'),
                  value: enabled,
                  onChanged: (v) => set(() => enabled = v),
                ),
                FoodPhoto(encoded: photo, size: 72),
                TextButton.icon(
                  onPressed: () async {
                    try {
                      final file = await ImagePicker().pickImage(
                        source: ImageSource.gallery,
                        maxWidth: 512,
                        maxHeight: 512,
                        imageQuality: 75,
                      );
                      if (file == null) return;
                      final data = base64Encode(await file.readAsBytes());
                      if (ctx.mounted) {
                        set(() {
                          if (data.length > 250000) {
                            error = 'Photo is too large.';
                          } else {
                            photo = data;
                            error = '';
                          }
                        });
                      }
                    } catch (_) {
                      if (ctx.mounted) {
                        set(() => error = 'Could not open the photo.');
                      }
                    }
                  },
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Choose photo'),
                ),
                if (photo != null)
                  TextButton(
                    onPressed: () => set(() => photo = null),
                    child: const Text('Remove photo'),
                  ),
                if (error.isNotEmpty)
                  Text(error, style: const TextStyle(color: Colors.red)),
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
              final amount = parseMoney(price);
              if (name.trim().isEmpty ||
                  amount == null ||
                  store
                      .get('foods')
                      .any(
                        (f) =>
                            f['id'] != food?['id'] &&
                            f['categoryId'] == category &&
                            f['name'].toString().toLowerCase() ==
                                name.trim().toLowerCase(),
                      )) {
                set(() => error = 'Enter a unique name and valid price.');
                return;
              }
              Navigator.pop(ctx, {
                'id': food?['id'] ?? newId(),
                'categoryId': category,
                'name': name.trim(),
                'priceSen': amount,
                'enabled': enabled,
                'photoBase64': photo,
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    await attempt(context, () => store.save('foods', result));
  }
}

class MenuPage extends StatefulWidget {
  final PosStore store;
  const MenuPage(this.store, {super.key});
  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  String search = '';
  String? category;
  @override
  Widget build(BuildContext context) {
    final cats = widget.store.get('categories'),
        names = {for (final c in cats) c['id']: c['name']};
    final foods =
        widget.store
            .get('foods')
            .where(
              (f) =>
                  (category == null || f['categoryId'] == category) &&
                  '${f['name']} ${names[f['categoryId']]}'
                      .toLowerCase()
                      .contains(search.toLowerCase().trim()),
            )
            .toList()
          ..sort(
            (a, b) => a['name'].toString().compareTo(b['name'].toString()),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(
          'Food menu',
          'Manage categories, prices and photos.',
          action: FilledButton.icon(
            onPressed: cats.isEmpty
                ? null
                : () => editFood(context, widget.store),
            icon: const Icon(Icons.add),
            label: const Text('Add food'),
          ),
        ),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Find menu item',
          ),
          onChanged: (v) => setState(() {
            search = v;
            category = null;
          }),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: category == null,
                onSelected: (_) => setState(() => category = null),
              ),
              for (final c in cats)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    label: Text(c['name'].toString()),
                    selected: category == c['id'],
                    onSelected: (_) =>
                        setState(() => category = c['id'] as String),
                  ),
                ),
            ],
          ),
        ),
        Wrap(
          children: [
            TextButton.icon(
              onPressed: () => editCategory(context, widget.store),
              icon: const Icon(Icons.add),
              label: const Text('Add category'),
            ),
            if (category != null)
              TextButton.icon(
                onPressed: () => editCategory(
                  context,
                  widget.store,
                  cats.firstWhere((c) => c['id'] == category),
                ),
                icon: const Icon(Icons.edit),
                label: const Text('Edit category'),
              ),
          ],
        ),
        Expanded(
          child: foods.isEmpty
              ? const EmptyMessage(
                  Icons.restaurant_menu,
                  'No food found',
                  'Add a category and food, or change your search.',
                )
              : ListView(
                  children: [
                    for (final f in foods)
                      Card(
                        child: ListTile(
                          leading: FoodPhoto(
                            encoded: f['photoBase64'] as String?,
                          ),
                          title: Text(f['name'].toString()),
                          subtitle: Text(
                            '${names[f['categoryId']]} · ${money(number(f['priceSen']))}${f['enabled'] == false ? ' · Disabled' : ''}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Edit food',
                            icon: const Icon(Icons.edit),
                            onPressed: () => editFood(context, widget.store, f),
                          ),
                          onTap: () => editFood(context, widget.store, f),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

Future<void> addExpense(BuildContext context, PosStore store) async {
  String category = 'STOCK', amount = '', date = today(), note = '', error = '';
  final result = await showDialog<Json>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Add expense'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final c in expenseTypes)
                    DropdownMenuItem(value: c, child: Text(label(c))),
                ],
                onChanged: (v) => category = v!,
              ),
              TextField(
                onChanged: (v) => amount = v,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Amount (RM)'),
              ),
              TextFormField(
                initialValue: date,
                onChanged: (v) => date = v,
                decoration: const InputDecoration(
                  labelText: 'Date (YYYY-MM-DD)',
                ),
              ),
              TextField(
                onChanged: (v) => note = v,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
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
              final value = parseMoney(amount),
                  parsed = DateTime.tryParse(date);
              if (value == null ||
                  parsed == null ||
                  dayString(parsed) != date) {
                set(() => error = 'Enter a valid amount and date.');
                return;
              }
              Navigator.pop(ctx, {
                'id': newId(),
                'category': category,
                'amountSen': value,
                'date': date,
                'note': note.trim(),
                'voided': false,
                'updatedAtMillis': nowMs(),
              });
            },
            child: const Text('Save expense'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    await attempt(context, () => store.save('expenses', result));
  }
}

class MoneyOutPage extends StatelessWidget {
  final PosStore store;
  const MoneyOutPage(this.store, {super.key});
  @override
  Widget build(BuildContext context) {
    final expenses = store.get('expenses').toList()
      ..sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(
          'Money out',
          'Record spending on stock, rent, wages and more.',
          action: FilledButton.icon(
            onPressed: () => addExpense(context, store),
            icon: const Icon(Icons.add),
            label: const Text('Add expense'),
          ),
        ),
        Expanded(
          child: expenses.isEmpty
              ? const EmptyMessage(
                  Icons.account_balance_wallet,
                  'No expenses yet',
                  'Add an expense to include it in reports.',
                )
              : ListView(
                  children: [
                    for (final e in expenses)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.outbox),
                          title: Text(label(e['category'] as String?)),
                          subtitle: Text(
                            '${e['date']} · ${money(number(e['amountSen']))}${e['note'].toString().isEmpty ? '' : ' · ${e['note']}'}',
                          ),
                          trailing: e['voided'] == true
                              ? const Text('Voided')
                              : TextButton(
                                  onPressed: () async {
                                    final yes = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Void expense?'),
                                        content: const Text(
                                          'It will remain in history and stop counting in reports.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: const Text('Keep'),
                                          ),
                                          FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: const Text('Void'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (yes == true && context.mounted) {
                                      await attempt(
                                        context,
                                        () => store.save('expenses', {
                                          ...e,
                                          'voided': true,
                                          'updatedAtMillis': nowMs(),
                                        }),
                                      );
                                    }
                                  },
                                  child: const Text('Void'),
                                ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
