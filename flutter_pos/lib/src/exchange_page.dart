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
  late final TextEditingController endpoint = TextEditingController(
    text: widget.store.setting('endpoint') ?? '',
  );
  bool busy = false;
  @override
  void dispose() {
    endpoint.dispose();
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
        content: const Text(
          'Records are matched by ID. Existing records with the same ID may be updated. Export a copy first if you need to keep it.',
        ),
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

  @override
  Widget build(BuildContext context) {
    final conflict = (widget.store.setting('conflict') ?? '').isNotEmpty;
    return ListView(
      children: [
        const Heading(
          'Data exchange',
          'Move records between the old Android app, this app and the dashboard.',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Files', style: Theme.of(context).textTheme.titleLarge),
                const Text(
                  'Export a snapshot before transferring devices. Import merges records by ID.',
                ),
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
                Text(
                  'Service sync',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'Enter the HTTPS address of the running dashboard service. Sync runs when the app opens or resumes and every 15 minutes while it is open.',
                ),
                TextField(
                  controller: endpoint,
                  decoration: const InputDecoration(
                    labelText: 'Service address',
                    hintText: 'https://…',
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => run(
                          () => syncData(widget.store, endpoint.text),
                          'Sync finished.',
                        ),
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync now'),
                ),
                if (conflict) ...[
                  const Text(
                    'The menu changed on both devices. Choose which version to keep.',
                  ),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => run(
                                () => resolveCatalog(widget.store, true),
                                'Service menu selected.',
                              ),
                        child: const Text('Use service menu'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => run(
                                () => resolveCatalog(widget.store, false),
                                'Local menu selected. Sync again to send it.',
                              ),
                        child: const Text('Keep this menu'),
                      ),
                    ],
                  ),
                ],
                if (widget.store.setting('revision')?.isNotEmpty == true)
                  Text(
                    'Last catalog revision: ${widget.store.setting('revision')}',
                  ),
                if (int.tryParse(widget.store.setting('lastSync') ?? '')
                    case final time?)
                  Text('Last sync: ${dayString(restaurantTime(time))}'),
                if ((widget.store.setting('outbox') ?? '').isNotEmpty)
                  const Text(
                    'A pending copy will be retried on the next sync.',
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
