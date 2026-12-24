import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'src/analytics.dart';
import 'src/app_theme.dart';
import 'src/cash_pages.dart';
import 'src/dashboard_page.dart';
import 'src/exchange_page.dart';
import 'src/exchange.dart';
import 'src/management_pages.dart';
import 'src/order_pages.dart';
import 'src/pos_store.dart';
import 'src/report_pages.dart';
import 'src/sales_pages.dart';
import 'src/ui_common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // sqflite's native plugin registers its own factory on Android/iOS.
  // Flutter Web needs the WebAssembly + IndexedDB implementation instead.
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }
  final store = PosStore();
  try {
    await store.open();
    runApp(JposApp(store: store));
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(child: Text('Could not open the local database. $e')),
        ),
      ),
    );
  }
}

class JposApp extends StatelessWidget {
  final PosStore store;
  const JposApp({super.key, required this.store});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => MaterialApp(
      title: 'J-POS',
      debugShowCheckedModeBanner: false,
      theme: buildJposTheme(store.setting('theme')),
      home: HomePage(store),
    ),
  );
}

const destinations = [
  ('Dashboard', Icons.dashboard),
  ('Cashier', Icons.table_restaurant),
  ('Food menu', Icons.restaurant_menu),
  ('Cash management', Icons.account_balance_wallet),
  ('Sales history', Icons.history),
  ('Sales reports', Icons.bar_chart),
  ('Sales help', Icons.lightbulb_outline),
  ('Data exchange', Icons.sync),
  ('Settings', Icons.settings_outlined),
];

class HomePage extends StatefulWidget {
  final PosStore store;
  const HomePage(this.store, {super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int selected = 0;
  bool adminUnlocked = false;

  @override
  void initState() {
    super.initState();
    selected = switch (widget.store.setting('openingView')) {
      'sales' => 1,
      'slips' => 1,
      _ => 0,
    };
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _remindEod());
  }

  Future<void> _remindEod() async {
    if (!mounted) return;
    final store = widget.store;
    final yesterday = _shiftDay(today(), -1);
    final session = store
        .get('cashSessions')
        .where((s) => s['id'] == yesterday)
        .firstOrNull;
    final hasActivity = store.get('orders').any((o) {
      final p = o['payment'];
      if (p is! Map) return false;
      final paidAt = number(p['paidAtMillis']);
      return paidAt > 0 && dayString(restaurantTime(paidAt)) == yesterday;
    });
    if (!hasActivity) return;
    if (session != null && session['closedAtMillis'] != null) return;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Close yesterday first'),
        content: Text(
          'Yesterday ($yesterday) has sales but the day is not closed yet. Please count and close cash before continuing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => selected = destinations.indexWhere((d) => d.$1 == 'Cash management'));
            },
            child: const Text('Open cash management'),
          ),
        ],
      ),
    );
  }

  String _shiftDay(String date, int days) {
    final d = DateTime.parse(date);
    return dayString(d.add(Duration(days: days)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        adminUnlocked &&
        widget.store.hasAdminPin) {
      setState(() => adminUnlocked = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> newOrder({String? table, String channel = 'TAKEAWAY'}) async {
    final store = widget.store;
    final yesterday = _shiftDay(today(), -1);
    final session = store
        .get('cashSessions')
        .where((s) => s['id'] == yesterday)
        .firstOrNull;
    final hasActivity = store.get('orders').any((o) {
      final p = o['payment'];
      if (p is! Map) return false;
      final paidAt = number(p['paidAtMillis']);
      return paidAt > 0 && dayString(restaurantTime(paidAt)) == yesterday;
    });
    if (hasActivity && (session == null || session['closedAtMillis'] == null)) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Close yesterday first'),
          content: Text(
            'Yesterday ($yesterday) is not closed. Close cash before new sales?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue anyway'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Open cash management'),
            ),
          ],
        ),
      );
      if (proceed == false || proceed == null) {
        if (mounted) {
          setState(() => selected = destinations.indexWhere((d) => d.$1 == 'Cash management'));
        }
        return;
      }
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            NewOrderPage(widget.store, tableId: table, channel: channel),
      ),
    );
  }

  void exchange() => setState(
    () => selected = destinations.indexWhere((d) => d.$1 == 'Data exchange'),
  );
  Widget brand({bool compact = false}) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/jpos_mark.png',
          width: 36,
          height: 48,
          fit: BoxFit.contain,
        ),
        if (!compact) ...[
          const SizedBox(width: 10),
          SizedBox(
            width: 156,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'J-POS',
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                    color: scheme.primary,
                  ),
                ),
                Text(
                  'Nasi Padang Sungai Udang',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
  Widget page() {
    if (selected >= 2 && widget.store.hasAdminPin && !adminUnlocked) {
      return AdminLockPage(
        widget.store,
        onUnlocked: () => setState(() => adminUnlocked = true),
      );
    }
    return switch (selected) {
      0 => DashboardPage(
        widget.store,
        reports: () => setState(() => selected = 5),
      ),
      1 => SalesFloor(widget.store, newOrder: newOrder),
      2 => MenuPage(widget.store),
      3 => CashManagementPage(widget.store),
      4 => HistoryPage(widget.store),
      5 => ReportsPage(widget.store, exchange: exchange),
      6 => HelpPage(widget.store),
      7 => ExchangePage(widget.store),
      _ => SettingsPage(widget.store),
    };
  }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 700, full = box.maxWidth >= 1000;
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: wide
              ? null
              : AppBar(
                  title: brand(),
                  actions: [
                    if (widget.store.hasAdminPin && adminUnlocked)
                      IconButton(
                        tooltip: 'Lock management screens',
                        onPressed: () => setState(() => adminUnlocked = false),
                        icon: const Icon(Icons.lock_outline),
                      ),
                  ],
                ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: selected < 4 ? selected : 4,
                  onDestinationSelected: (i) async {
                    if (i < 4) {
                      setState(() => selected = i);
                      return;
                    }
                    final choice = await showModalBottomSheet<int>(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var n = 4; n < destinations.length; n++)
                              ListTile(
                                leading: Icon(destinations[n].$2),
                                title: Text(destinations[n].$1),
                                onTap: () => Navigator.pop(ctx, n),
                              ),
                          ],
                        ),
                      ),
                    );
                    if (choice != null && mounted) {
                      setState(() => selected = choice);
                    }
                  },
                  destinations: [
                    for (var i = 0; i < 4; i++)
                      NavigationDestination(
                        icon: Icon(destinations[i].$2),
                        label: destinations[i].$1,
                      ),
                    const NavigationDestination(
                      icon: Icon(Icons.more_horiz),
                      label: 'More',
                    ),
                  ],
                ),
          floatingActionButton: RobotBuddy(store: widget.store),
          body: SafeArea(
            child: Row(
              children: [
                if (wide) ...[
                  SizedBox(
                    width: full ? 220 : 92,
                    child: Material(
                      color: scheme.surface,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: brand(compact: !full),
                          ),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              children: [
                                for (var i = 0; i < destinations.length; i++)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                    ),
                                    child: full
                                        ? ListTile(
                                            selected: selected == i,
                                            selectedTileColor:
                                                scheme.primaryContainer,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            leading: Icon(destinations[i].$2),
                                            title: Text(destinations[i].$1),
                                            onTap: () =>
                                                setState(() => selected = i),
                                          )
                                        : InkWell(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            onTap: () =>
                                                setState(() => selected = i),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 8,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: selected == i
                                                    ? scheme.primaryContainer
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: Column(
                                                children: [
                                                  Icon(
                                                    destinations[i].$2,
                                                    color: selected == i
                                                        ? scheme.primary
                                                        : scheme
                                                              .onSurfaceVariant,
                                                  ),
                                                  Text(
                                                    destinations[i].$1,
                                                    textAlign: TextAlign.center,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: selected == i
                                                          ? scheme.onPrimaryContainer
                                                          : scheme
                                                                .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                  ),
                              ],
                            ),
                          ),
                          if (widget.store.hasAdminPin && adminUnlocked)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: TextButton.icon(
                                onPressed: () =>
                                    setState(() => adminUnlocked = false),
                                icon: const Icon(Icons.lock_outline),
                                label: Text(full ? 'Lock' : ''),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.all(wide ? 20 : 12),
                    child: KeyedSubtree(key: ValueKey(selected), child: page()),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class AdminLockPage extends StatefulWidget {
  final PosStore store;
  final VoidCallback onUnlocked;
  const AdminLockPage(this.store, {super.key, required this.onUnlocked});
  @override
  State<AdminLockPage> createState() => _AdminLockPageState();
}

class _AdminLockPageState extends State<AdminLockPage> {
  final pin = TextEditingController();
  String? error;
  bool checking = false;
  @override
  void dispose() {
    pin.dispose();
    super.dispose();
  }

  Future<void> unlock() async {
    setState(() {
      checking = true;
      error = null;
    });
    final ok = await widget.store.verifyAdminPin(pin.text.trim());
    if (!mounted) return;
    setState(() {
      checking = false;
      if (ok) {
        pin.clear();
        widget.onUnlocked();
      } else {
        error = 'The PIN is wrong. Try again.';
      }
    });
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 40,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  'Management screens are locked',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Enter the admin PIN.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pin,
                  obscureText: true,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => checking ? null : unlock(),
                  decoration: InputDecoration(
                    labelText: 'Admin PIN',
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: checking ? null : unlock,
                  icon: const Icon(Icons.lock_open),
                  label: Text(checking ? 'Checking…' : 'Unlock'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

String _stamp(int ms) {
  final t = restaurantTime(ms);
  return '${dayString(t)} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class SettingsPage extends StatefulWidget {
  final PosStore store;
  const SettingsPage(this.store, {super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  void initState() {
    super.initState();
    geminiKey.text = widget.store.setting('geminiApiKey') ?? '';
    geminiModel.text = widget.store.setting('geminiModel') ?? '';
  }

  final pinCurrent = TextEditingController();
  final pinNew = TextEditingController();
  final pinConfirm = TextEditingController();
  final geminiKey = TextEditingController(
    text: '',
  );
  final geminiModel = TextEditingController(
    text: '',
  );
  @override
  void dispose() {
    pinCurrent.dispose();
    pinNew.dispose();
    pinConfirm.dispose();
    geminiKey.dispose();
    geminiModel.dispose();
    super.dispose();
  }

  Future<void> setPin() async {
    final next = pinNew.text.trim();
    if (!RegExp(r'^\d{4,8}$').hasMatch(next)) {
      notice(context, 'Use a 4 to 8 digit PIN.');
      return;
    }
    if (next != pinConfirm.text.trim()) {
      notice(context, 'The new PIN and confirmation do not match.');
      return;
    }
    final store = widget.store;
    if (store.hasAdminPin && !await store.verifyAdminPin(pinCurrent.text.trim())) {
      if (mounted) notice(context, 'The current PIN is wrong.');
      return;
    }
    try {
      await store.setAdminPin(next);
      if (mounted) {
        pinCurrent.clear();
        pinNew.clear();
        pinConfirm.clear();
        notice(context, 'Admin PIN saved.');
      }
    } catch (e) {
      if (mounted) notice(context, e.toString().replaceFirst('Invalid argument(s): ', ''));
    }
  }

  Future<void> saveGemini() async {
    final store = widget.store;
    await attempt(
      context,
      () async {
        await store.setSetting('geminiApiKey', geminiKey.text.trim());
        await store.setSetting('geminiModel', geminiModel.text.trim());
      },
    );
    if (mounted) notice(context, 'Gemini settings saved.');
  }

  Future<void> removePin() async {
    final store = widget.store;
    try {
      await store.clearAdminPin(pinCurrent.text.trim());
      if (mounted) {
        pinCurrent.clear();
        pinNew.clear();
        pinConfirm.clear();
        notice(context, 'Admin PIN removed. Management screens are open.');
      }
    } catch (e) {
      if (mounted) notice(context, e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> resetHistory() async {
    final store = widget.store;
    String operator = '', confirm = '';
    String? error;
    final result = await showDialog<Json>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Reset system history?'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'This clears all orders, expenses, cash movements, cash sessions and the audit log. Menu, tables and settings are kept.',
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    onChanged: (v) => operator = v,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Your name'),
                  ),
                  TextField(
                    onChanged: (v) => confirm = v,
                    decoration: InputDecoration(
                      labelText: 'Type RESET to confirm',
                      errorText: error,
                    ),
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
                if (operator.trim().isEmpty) {
                  set(() => error = 'Enter your name.');
                  return;
                }
                if (confirm.trim().toUpperCase() != 'RESET') {
                  set(() => error = 'Type RESET to confirm.');
                  return;
                }
                Navigator.pop(ctx, {'operator': operator.trim()});
              },
              child: const Text('Clear all history'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      await attempt(
        context,
        () => store.resetHistory(operator: result['operator'] as String),
      );
      if (mounted) notice(context, 'System history cleared.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final logs = store.get('auditLog').toList()
      ..sort((a, b) => number(b['atMillis']).compareTo(number(a['atMillis'])));
    return ListView(
      children: [
        const Heading('Settings', ''),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Color theme', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in themeChoices)
                      ChoiceChip(
                        showCheckmark: false,
                        avatar: CircleAvatar(
                          backgroundColor: c.accent,
                          radius: 8,
                        ),
                        label: Text(c.name),
                        selected:
                            (store.setting('theme') ?? themeChoices.first.id) ==
                            c.id,
                        onSelected: (_) => attempt(
                          context,
                          () => store.setSetting('theme', c.id),
                        ),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Opening view', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final choice in [
                      ('dashboard', 'Dashboard'),
                      ('slips', 'Order slips'),
                      ('sales', 'Sales floor'),
                    ])
                      ChoiceChip(
                        label: Text(choice.$2),
                        selected:
                            (store.setting('openingView') ?? 'dashboard') ==
                            choice.$1,
                        onSelected: (_) => attempt(
                          context,
                          () => store.setSetting('openingView', choice.$1),
                        ),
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
                Text('Admin PIN', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                if (store.hasAdminPin) ...[
                  TextField(
                    controller: pinCurrent,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Current PIN'),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: pinNew,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: store.hasAdminPin ? 'New PIN' : 'PIN',
                    hintText: '4-8 digits',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pinConfirm,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Repeat PIN'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: setPin,
                      child: Text(store.hasAdminPin ? 'Change PIN' : 'Set PIN'),
                    ),
                    if (store.hasAdminPin)
                      TextButton(
                        onPressed: removePin,
                        child: const Text('Remove PIN'),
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
                Text('AI advice (Gemini)', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                TextField(
                  controller: geminiKey,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Gemini API key',
                    hintText: 'Paste your Google AI Studio key',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: geminiModel,
                  decoration: const InputDecoration(
                    labelText: 'Model (optional)',
                    hintText: 'gemini-3.5-flash-lite',
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    onPressed: saveGemini,
                    child: const Text('Save Gemini settings'),
                  ),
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
                Text('Reset history', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Clear all orders, expenses, cash movements and audit log.'),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: resetHistory,
                    icon: const Icon(Icons.delete_forever),
                    label: const Text('Reset system history'),
                  ),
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
                Text('Audit log', style: Theme.of(context).textTheme.titleLarge),
                if (logs.isEmpty) const Text('No actions yet.'),
                for (final entry in logs.take(50))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text('${entry['action']} · ${entry['actor']}'),
                    subtitle: Text('${entry['detail']}\n${_stamp(number(entry['atMillis']))}'),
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

class RobotBuddy extends StatefulWidget {
  final PosStore store;
  const RobotBuddy({super.key, required this.store});

  @override
  State<RobotBuddy> createState() => _RobotBuddyState();
}

class _RobotBuddyState extends State<RobotBuddy>
    with SingleTickerProviderStateMixin {
  late final AnimationController _idle;

  @override
  void initState() {
    super.initState();
    _idle = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    final isTest = WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (!isTest) _idle.repeat(reverse: true);
  }

  @override
  void dispose() {
    _idle.dispose();
    super.dispose();
  }

  Future<void> _openChat() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _JposAssistantChat(store: widget.store),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _idle,
      builder: (context, child) {
        final bob = 3.5 * (0.5 - (_idle.value - 0.5).abs());
        return Transform.translate(
          offset: Offset(0, -bob),
          child: FloatingActionButton.extended(
            heroTag: 'robotBuddy',
            onPressed: _openChat,
            icon: Image.asset('assets/jpos_ai_robot.png', width: 30, height: 30, fit: BoxFit.contain),
            label: const Text('Ask Johan AI'),
          ),
        );
      },
    );
  }
}

class _JposAssistantChat extends StatefulWidget {
  final PosStore store;
  const _JposAssistantChat({required this.store});

  @override
  State<_JposAssistantChat> createState() => _JposAssistantChatState();
}

class _JposAssistantChatState extends State<_JposAssistantChat>
    with SingleTickerProviderStateMixin {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final AnimationController _motion;
  final List<Map<String, String>> _messages = [];
  bool _thinking = false;
  String _activity = 'Ready to help';

  static const _suggestions = [
    'How much did we earn today?',
    'Which lauk sold the most?',
    'How much cash should be in the drawer?',
    'What should we improve?',
  ];

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _messages.add({
      'role': 'assistant',
      'text': 'Hi! I’m Johan, your POS assistant. I can explain your sales, check recorded figures and help you understand what is happening in the business.',
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? suggested]) async {
    final question = (suggested ?? _input.text).trim();
    if (question.isEmpty || _thinking) return;

    setState(() {
      _messages.add({'role': 'user', 'text': question});
      _thinking = true;
      _activity = 'Thinking about your question…';
      _input.clear();
    });
    _scrollToBottom();

    String response;
    final store = widget.store;
    final hasGemini = (store.setting('geminiApiKey') ?? '').trim().isNotEmpty;
    try {
      if (hasGemini) {
        // Keep the current chat context, but exclude Johan's initial welcome
        // and the newest question (which is sent separately with POS context).
        final history = _messages
            .skip(1)
            .take(_messages.length - 2)
            .toList()
            .map((message) => Map<String, String>.from(message))
            .toList();
        response = await askSalesAi(
          store,
          question,
          'DAY',
          reportRange('DAY', 0),
          conversationHistory: history,
        );
        if (response.trim().isEmpty) {
          response = 'I couldn’t form an answer from the available figures. Try asking about sales, orders, cash or food performance.';
        }
      } else {
        response = answerQuestion(
          question,
          store.get('orders'),
          expenses: store.get('expenses'),
          cashMovements: store.get('cashMovements'),
          cashSessions: store.get('cashSessions'),
          foods: store.get('foods'),
        );
        response = '$response\n\nThis answer was calculated locally from your POS records. Add a Gemini key in Settings to enable AI-generated business explanations.';
      }
    } catch (_) {
      response = answerQuestion(
        question,
        store.get('orders'),
        expenses: store.get('expenses'),
        cashMovements: store.get('cashMovements'),
        cashSessions: store.get('cashSessions'),
        foods: store.get('foods'),
      );
      response = '$response\n\nI couldn’t reach the AI service, so I used the offline sales helper instead.';
    }

    if (!mounted) return;
    setState(() {
      _messages.add({'role': 'assistant', 'text': response});
      _thinking = false;
      _activity = 'Ready to help';
    });
    _scrollToBottom();
  }

  Widget _robot({double size = 48}) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Image.asset('assets/jpos_ai_robot.png', fit: BoxFit.contain),
    );
  }

  Widget _bubble(Map<String, String> message) {
    final isUser = message['role'] == 'user';
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isUser) ...[_robot(size: 30), const SizedBox(width: 7)],
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: isUser ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(17),
                    topRight: const Radius.circular(17),
                    bottomLeft: Radius.circular(isUser ? 17 : 5),
                    bottomRight: Radius.circular(isUser ? 5 : 17),
                  ),
                ),
                child: SelectableText(
                  message['text'] ?? '',
                  style: TextStyle(color: scheme.onSurface),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 620,
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
              color: scheme.surfaceContainerLow,
              child: Row(
                children: [
                  AnimatedBuilder(
                    animation: _motion,
                    builder: (_, child) {
                      final bob = _thinking
                          ? 4 * (0.5 - (_motion.value - 0.5).abs())
                          : 2 * (0.5 - (_motion.value - 0.5).abs());
                      return Transform.translate(
                        offset: Offset(0, -bob),
                        child: child,
                      );
                    },
                    child: _robot(size: 54),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Johan AI', style: Theme.of(context).textTheme.titleLarge),
                        Text(
                          _thinking ? 'Thinking…' : _activity,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close chat',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                children: [
                  for (final message in _messages) ...[
                    _bubble(message),
                    const SizedBox(height: 12),
                  ],
                  if (_thinking)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          _robot(size: 30),
                          const SizedBox(width: 8),
                          const Text('Johan is thinking…'),
                          const SizedBox(width: 8),
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ],
                      ),
                    ),
                  if (_messages.length == 1 && !_thinking) ...[
                    const SizedBox(height: 8),
                    Text('You can ask things like:', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 8),
                    for (final suggestion in _suggestions)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: ActionChip(
                            avatar: const Icon(Icons.auto_awesome, size: 16),
                            label: Text(suggestion),
                            onPressed: () => _send(suggestion),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 500,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Message Johan AI…',
                        counterText: '',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Send message',
                    onPressed: _thinking ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Sales answers use records stored in this POS.',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
