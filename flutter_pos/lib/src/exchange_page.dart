import 'package:material_ui/material_ui.dart';

import 'exchange.dart';
import 'pos_store.dart';
import 'ui_common.dart';

class ExchangePage extends StatefulWidget {
  final PosStore store;
  const ExchangePage(this.store, {super.key});
  @override
  State<ExchangePage> createState() => _ExchangePageState();
}

class _ExchangePageState extends State<ExchangePage> {
  bool busy = false;
  @override
  void dispose() {
    super.dispose();
  }

  Future<void> run(Future<void> Function() action, String success) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (mounted) notice(context, success);
    } catch (e) {
      if (mounted) {
        notice(context, e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> import() async {
    final data = await pickData();
    if (data == null || !mounted) return;
    final catalog = data['format'] == 'nasipadang-catalog';
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(catalog ? 'Import catalog?' : 'Import snapshot?'),
        content: const Text('Records with the same ID may be updated.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await widget.store.mergeImport(data);
      if (mounted) notice(context, 'Import complete.');
    }
  }

  Future<void> resetHistory() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset system history?'),
        content: const Text(
          'This clears all orders, expenses, cash movements, cash sessions, archived periods and the audit log. Menu, tables and settings are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear all history'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await run(() => widget.store.resetHistory(), 'System history cleared.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const Heading('Data exchange', ''),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Files', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => run(
                              () => exportData(widget.store),
                              'Snapshot export finished.',
                            ),
                      icon: const Icon(Icons.file_upload),
                      label: const Text('Export snapshot'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => run(
                              () => exportData(widget.store, catalog: true),
                              'Catalog export finished.',
                            ),
                      icon: const Icon(Icons.menu_book),
                      label: const Text('Export catalog'),
                    ),
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () => run(import, 'File selection finished.'),
                      icon: const Icon(Icons.file_download),
                      label: const Text('Import file'),
                    ),
                  ],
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
                Text('Reset', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Clear all orders, expenses, cash movements and audit log.'),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : resetHistory,
                    icon: const Icon(Icons.delete_forever),
                    label: const Text('Reset system history'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
