import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'src/exchange.dart';
import 'src/exchange_page.dart';
import 'src/management_pages.dart';
import 'src/order_pages.dart';
import 'src/pos_store.dart';
import 'src/report_pages.dart';
import 'src/sales_pages.dart';
import 'src/ui_common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  Widget build(BuildContext context) => MaterialApp(
    title: 'J-POS',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: brandOrange),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(backgroundColor: paper),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
      cardTheme: const CardThemeData(
        color: Colors.white,
        margin: EdgeInsets.symmetric(vertical: 4),
      ),
    ),
    home: HomePage(store),
  );
}

const destinations = [
  ('Order slips', Icons.receipt_long),
  ('Sales', Icons.table_restaurant),
  ('Food menu', Icons.restaurant_menu),
  ('Money out', Icons.account_balance_wallet),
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
  Timer? syncTimer;

  @override
  void initState() {
    super.initState();
    selected = widget.store.setting('openingView') == 'sales' ? 1 : 0;
    WidgetsBinding.instance.addObserver(this);
    startSyncTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) syncWhenOpen();
    });
  }

  void startSyncTimer() {
    syncTimer?.cancel();
    syncTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => syncWhenOpen(),
    );
  }

  Future<void> syncWhenOpen() async {
    final endpoint = widget.store.setting('endpoint') ?? '';
    if (endpoint.isEmpty) return;
    try {
      await syncData(widget.store, endpoint);
    } catch (_) {
      // The saved pending copy is retried when the app next resumes or syncs.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      startSyncTimer();
      syncWhenOpen();
    } else {
      syncTimer?.cancel();
    }
  }

  @override
  void dispose() {
    syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void newOrder({String? table, String channel = 'TAKEAWAY'}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            NewOrderPage(widget.store, tableId: table, channel: channel),
      ),
    );
  }

  void exchange() => setState(() => selected = 7);
  Widget brand({bool compact = false}) => Row(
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
        const SizedBox(
          width: 156,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'J-POS',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: brandOrange,
                ),
              ),
              Text(
                'Nasi Padang Sungai Udang',
                style: TextStyle(fontSize: 11, color: brandTeal),
              ),
            ],
          ),
        ),
      ],
    ],
  );
  Widget page() => switch (selected) {
    0 => SlipBoard(widget.store, newOrder: newOrder),
    1 => SalesFloor(widget.store, newOrder: newOrder),
    2 => MenuPage(widget.store),
    3 => MoneyOutPage(widget.store),
    4 => HistoryPage(widget.store),
    5 => ReportsPage(widget.store, exchange: exchange),
    6 => HelpPage(widget.store),
    7 => ExchangePage(widget.store),
    _ => SettingsPage(widget.store),
  };
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 700, full = box.maxWidth >= 1000;
        return Scaffold(
          appBar: wide ? null : AppBar(title: brand()),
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
          body: SafeArea(
            child: Row(
              children: [
                if (wide) ...[
                  SizedBox(
                    width: full ? 220 : 92,
                    child: Material(
                      color: Colors.white,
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
                                            selectedTileColor: const Color(
                                              0xffffe4d6,
                                            ),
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
                                                    ? const Color(0xffffe4d6)
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: Column(
                                                children: [
                                                  Icon(destinations[i].$2),
                                                  Text(
                                                    destinations[i].$1,
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      fontSize: 10,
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

class SettingsPage extends StatelessWidget {
  final PosStore store;
  const SettingsPage(this.store, {super.key});

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const Heading('Settings', 'Choose the view shown when J-POS opens.'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Opening view',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final choice in [
                    ('slips', 'Order slips'),
                    ('sales', 'Sales floor'),
                  ])
                    ChoiceChip(
                      label: Text(choice.$2),
                      selected:
                          (store.setting('openingView') ?? 'slips') ==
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
    ],
  );
}
