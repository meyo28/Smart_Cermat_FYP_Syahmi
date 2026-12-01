import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'models/wallet_state.dart';
import 'models/database_helper.dart';
import 'services/auth_service.dart';
import 'services/loan_reminders.dart';
import 'pages/home_page.dart';
import 'pages/wallet_page.dart';
import 'pages/insights_page.dart';
import 'pages/ai_page.dart';
import 'pages/more_page.dart';
import 'pages/login_page.dart';
import 'pages/wallet_editor_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartCermatApp());
}

class SmartCermatApp extends StatelessWidget {
  const SmartCermatApp({super.key});

  @override
  Widget build(BuildContext context) {
    // WalletState is loaded after login (see RootGate), once we know which
    // account's database to read.
    return ChangeNotifierProvider(
      create: (_) => WalletState(),
      child: MaterialApp(
        title: 'SmartCermat',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          primaryColor: const Color(0xFF00796B),
          scaffoldBackgroundColor: const Color(0xFFF8F9FA),
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00796B)),
          textTheme: GoogleFonts.poppinsTextTheme(),
          useMaterial3: true,
        ),
        home: const RootGate(),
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

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final GlobalKey<HomePageState> _homeKey = GlobalKey<HomePageState>();
  final GlobalKey<InsightsPageState> _reportsKey =
      GlobalKey<InsightsPageState>();

  @override
  Widget build(BuildContext context) {
    final walletState = context.watch<WalletState>();

    if (!walletState.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final pages = [
      HomePage(
        key: _homeKey,
        onOpenAI: () => setState(() => _index = 3),
        onOpenProfile: () => setState(() => _index = 4),
        onSeeAll: () => setState(() => _index = 1),
      ),
      const WalletPage(),
      InsightsPage(key: _reportsKey),
      const AIPage(),
      const MorePage(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _index,
        onTap: (i) {
          setState(() => _index = i);
          if (i == 2) _reportsKey.currentState?.reload();
        },
        selectedItemColor: const Color(0xFF00796B),
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.account_balance_wallet), label: 'Wallet'),
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart), label: 'Reports'),
          BottomNavigationBarItem(icon: Icon(Icons.smart_toy), label: 'AI'),
          BottomNavigationBarItem(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
      floatingActionButton: null,
    );
  }
}