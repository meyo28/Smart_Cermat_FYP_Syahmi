import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'models/wallet_state.dart';
import 'models/database_helper.dart';
import 'services/auth_service.dart';
import 'services/cloud.dart';
import 'services/cloud_account.dart';
import 'services/loan_reminders.dart';
import 'services/sync_service.dart';
import 'pages/home_page.dart';
import 'pages/wallet_page.dart';
import 'pages/insights_page.dart';
import 'pages/ai_page.dart';
import 'pages/more_page.dart';
import 'pages/login_page.dart';
import 'pages/wallet_editor_page.dart';
import 'widgets/app_bottom_bar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Read the saved look first so the very first frame already has its colours.
  await ThemeController.instance.load();
  // What the server sent last time (articles, announcements, loan rules), so
  // everything works at once and offline. Then ask for fresh data in the
  // background; if the server cannot be reached nothing changes.
  await Cloud.instance.load();
  await startFirebase();
  runApp(const SmartCermatApp());
  unawaited(Cloud.instance.refresh());
}

class SmartCermatApp extends StatelessWidget {
  const SmartCermatApp({super.key});

  @override
  Widget build(BuildContext context) {
    // WalletState is loaded after login (see RootGate), once we know which
    // account's database to read.
    return ChangeNotifierProvider(
      create: (_) => WalletState(),
      // Rebuilt when the user picks another look in Appearance.
      child: ListenableBuilder(
        listenable: ThemeController.instance,
        builder: (context, _) => MaterialApp(
          title: 'SmartCermat',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: const RootGate(),
        ),
      ),
    );
  }
}

class RootGate extends StatefulWidget {
  const RootGate({super.key});
  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool? _loggedIn;
  bool? _needsSetup;

  @override
  void initState() {
    super.initState();
    _check();
  }

  /// Point the app at this account's own database and reload its wallets.
  Future<void> _enterAccount(String username) async {
    await DatabaseHelper().useUser(username);
    if (!mounted) return;
    final ws = context.read<WalletState>();
    ws.select(null);
    await ws.load();
    // Re-arm this account's loan/BNPL reminders (also after a phone restart).
    unawaited(LoanReminders.sync());
  }

  Future<void> _check() async {
    final user = await AuthService().currentUsername();
    final ok = user != null;
    if (ok) await _enterAccount(user);
    final done = ok ? await WalletSetup.isDone() : true;
    if (!mounted) return;
    setState(() {
      _loggedIn = ok;
      _needsSetup = !done;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loggedIn == null || _needsSetup == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_loggedIn!) {
      return LoginPage(onAuthSuccess: () async {
        final user = await AuthService().currentUsername();
        if (user != null) await _enterAccount(user);
        // On a new phone, fetch the user's records before deciding whether to
        // ask for a first wallet.
        final synced = await SyncService.instance.syncNow();
        if (synced.receivedWallets) await WalletSetup.markDone();
        if (synced.changed && context.mounted) {
          await context.read<WalletState>().load();
        }
        final done = await WalletSetup.isDone();
        if (!mounted) return;
        setState(() {
          _needsSetup = !done;
          _loggedIn = true;
        });
      });
    }
    if (_needsSetup!) {
      return WalletEditorPage(
        isSetup: true,
        onDone: () => setState(() => _needsSetup = false),
      );
    }
    return const MainShell();
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _index = 0;
  Timer? _syncTimer;
  final GlobalKey<HomePageState> _homeKey = GlobalKey<HomePageState>();
  final GlobalKey<WalletPageState> _walletKey = GlobalKey<WalletPageState>();
  final GlobalKey<MorePageState> _moreKey = GlobalKey<MorePageState>();
  final GlobalKey<InsightsPageState> _reportsKey =
      GlobalKey<InsightsPageState>();

  static const _tabs = [
    BarItem(Icons.home_rounded, 'Home'),
    BarItem(Icons.receipt_long_rounded, 'Transactions'),
    BarItem(Icons.bar_chart_rounded, 'Reports'),
    BarItem(Icons.smart_toy_rounded, 'AI'),
    BarItem(Icons.more_horiz_rounded, 'More'),
  ];

  // Cloud sync: on opening the app, on coming back to it, on leaving it, and
  // every half minute while it is on screen.
  @override
  void initState() {
    super.initState();
    if (!SyncService.instance.available) return;
    WidgetsBinding.instance.addObserver(this);
    SyncService.instance.addListener(_onSynced);
    _startSyncing();
  }

  void _startSyncing() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 30),
        (_) => unawaited(SyncService.instance.syncNow()));
    unawaited(SyncService.instance.syncNow());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _startSyncing();
    if (state == AppLifecycleState.paused) {
      _syncTimer?.cancel();
      unawaited(SyncService.instance.syncNow());
    }
  }

  /// Something arrived from the cloud: show it.
  Future<void> _onSynced() async {
    if (!mounted) return;
    await context.read<WalletState>().load();
    _homeKey.currentState?.reload(showSpinner: false);
    _walletKey.currentState?.reload();
    _reportsKey.currentState?.reload();
    _moreKey.currentState?.reload();
    unawaited(LoanReminders.sync());
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    SyncService.instance.removeListener(_onSynced);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Switch tab, and refresh the pages that show transactions so they never
  /// show old data (a transaction may have been added from another tab).
  void _selectTab(int i) {
    setState(() => _index = i);
    if (i == 0) _homeKey.currentState?.reload(showSpinner: false);
    if (i == 1) _walletKey.currentState?.reload();
    if (i == 2) _reportsKey.currentState?.reload();
    if (i == 4) _moreKey.currentState?.reload();
  }

  /// The centre +: go to Home and open Quick actions, so whatever gets added
  /// shows up there straight away.
  void _onAdd() {
    setState(() => _index = 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _homeKey.currentState?.openQuickActions();
    });
  }

  @override
  Widget build(BuildContext context) {
    final walletState = context.watch<WalletState>();

    if (!walletState.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final pages = [
      HomePage(
        key: _homeKey,
        onOpenAI: () => _selectTab(3),
        onOpenProfile: () => _selectTab(4),
        onSeeAll: () => _selectTab(1),
      ),
      WalletPage(key: _walletKey),
      InsightsPage(key: _reportsKey),
      const AIPage(),
      MorePage(key: _moreKey),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: AppBottomBar(
        items: _tabs,
        leftCount: 2, // Home, Wallet | + | Reports, AI, More
        currentIndex: _index,
        onTap: _selectTab,
        onAdd: _onAdd,
      ),
    );
  }
}