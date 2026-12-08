import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/category_data.dart';
import '../models/wallet_state.dart';
import '../services/auth_service.dart';
import '../widgets/announcement_banner.dart';
import '../widgets/learn_teaser.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/wallet_card.dart';
import 'add_transaction_sheet.dart';
import 'edit_transaction_sheet.dart';
import 'scan_receipt_page.dart';
import 'speak_or_type_sheet.dart';
import 'goal_page.dart';
import 'loans_page.dart';
import 'wallet_editor_page.dart';
import 'wallets_page.dart';
import '../theme/app_theme.dart';

class HomePage extends StatefulWidget {
  final VoidCallback onOpenAI;
  final VoidCallback onOpenProfile;
  final VoidCallback? onSeeAll;

  const HomePage({
    super.key,
    required this.onOpenAI,
    required this.onOpenProfile,
    this.onSeeAll,
  });

  @override
  State<HomePage> createState() => HomePageState();
}

class _WalletStats {
  final double balance;
  final double income;
  final double spent;
  const _WalletStats(this.balance, this.income, this.spent);
}

class HomePageState extends State<HomePage> {
  bool _hidden = false;
  double _total = 0.0;
  final Map<int, _WalletStats> _stats = {};
  List<Map<String, dynamic>> _transactions = [];
  bool _isLoading = true;
  String _userName = 'there';
  String? _photoPath;
  int? _lastWalletId;
  String _lastSig = '';
  PageController? _pageCtrl;

  @override
  void initState() {
    super.initState();
    // Defer so Provider is available.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ws = context.read<WalletState>();
      _lastWalletId = ws.activeWalletId;
      _loadData();
    });
  }

  @override
  void dispose() {
    _pageCtrl?.dispose();
    super.dispose();
  }

  String _sig(WalletState ws) =>
      ws.wallets.map((w) => '${w['id']}:${w['startingBalance']}').join(',');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ws = context.watch<WalletState>();
    final sig = _sig(ws);
    if (_lastWalletId != ws.activeWalletId || (_lastSig.isNotEmpty && sig != _lastSig)) {
      _lastWalletId = ws.activeWalletId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _syncPage();
        _loadData(showSpinner: false);
      });
    }
  }

  /// Keep the carousel on the active wallet when it changes from elsewhere.
  void _syncPage() {
    final c = _pageCtrl;
    if (c == null || !c.hasClients) return;
    final ws = context.read<WalletState>();
    final idx = ws.wallets.indexWhere((w) => w['id'] == ws.activeWalletId);
    if (idx >= 0 && (c.page?.round() ?? 0) != idx) {
      c.animateToPage(idx,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  Future<void> reload({bool showSpinner = true}) =>
      _loadData(showSpinner: showSpinner);

  /// Opens the Quick actions sheet (the centre + in the bottom bar calls this).
  Future<void> openQuickActions() => _openQuickActions();

  Future<void> _loadData({bool showSpinner = true}) async {
    if (showSpinner) setState(() => _isLoading = true);
    final ws = context.read<WalletState>();
    final db = DatabaseHelper();
    final now = DateTime.now();

    final stats = <int, _WalletStats>{};
    for (final w in ws.wallets) {
      final id = w['id'] as int;
      final balance = await db.getWalletBalance(id);
      final month = await db.getTransactionsForMonth(now, walletId: id);
      double income = 0;
      double spent = 0;
      for (final t in month) {
        final a = (t['amount'] as num).toDouble();
        if (a > 0) {
          income += a;
        } else {
          spent += a.abs();
        }
      }
      stats[id] = _WalletStats(balance, income, spent);
    }

    final total = await db.getTotalBalance();
    final txs = await db.getTransactions(walletId: ws.activeWalletId);
    final profile = await db.getProfile();
    final profileName = (profile?['name'] as String?)?.trim() ?? '';
    final username = await AuthService().currentDisplayName();
    final displayName = profileName.isNotEmpty
        ? profileName.split(' ').first
        : (username ?? 'there');

    if (!mounted) return;
    setState(() {
      _stats
        ..clear()
        ..addAll(stats);
      _total = total;
      _transactions = txs;
      _userName = displayName;
      _photoPath = profile?['photoPath'] as String?;
      _lastSig = _sig(ws);
      _isLoading = false;
    });
  }

  // ---- Navigation helpers -------------------------------------------------
  Future<void> _openAddSheet() async {
    final result = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => const AddTransactionSheet(),
    );
    if (result == true) _loadData();
  }

  Future<void> _openSpeakOrType() async {
    final result = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => const SpeakOrTypeSheet(),
    );
    if (result == true) _loadData();
  }

  Future<void> _openScan() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ScanReceiptPage()),
    );
    if (result == true) _loadData();
  }

  Future<void> _openGoals() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const GoalPage()),
    );
    if (mounted) _loadData();
  }

  Future<void> _openLoans() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoansPage()),
    );
    // Marking a payment as paid can add an expense.
    if (mounted) _loadData();
  }

  Future<void> _openWalletManager() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const WalletManagerPage()),
    );
    if (!mounted) return;
    // Wallets may have changed (created/renamed/deleted).
    await context.read<WalletState>().refreshAfterWalletChange();
    _loadData();
  }

  Future<void> _openNewWallet() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const WalletEditorPage()),
    );
    if (saved == true && mounted) _loadData();
  }

  Future<void> _openQuickActions() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Quick actions',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _quickTile(sheetCtx, Icons.edit_outlined,
                        'Add transaction', 'Log income or expense', _openAddSheet),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _quickTile(sheetCtx, Icons.camera_alt_outlined,
                        'Scan receipt', 'Reads the receipt for you', _openScan),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _quickTile(sheetCtx, Icons.flag_outlined,
                        'Add to savings', 'Fund your goal', _openGoals),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _quickTile(sheetCtx, Icons.mic_none, 'Speak or type',
                        'Say it, we fill it in', _openSpeakOrType),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickTile(BuildContext sheetCtx, IconData icon, String title,
      String subtitle, VoidCallback action) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(sheetCtx);
        action();
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: AppColors.accentSoft, shape: BoxShape.circle),
              child: Icon(icon, size: 20, color: AppColors.accent),
            ),
            const SizedBox(height: 10),
            Text(title,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 2),
            Text(subtitle,
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }

  // ---- Build --------------------------------------------------------------
  String _money(double v) => _hidden ? 'RM ***.**' : 'RM ${v.toStringAsFixed(2)}';

  String _typeLabel(String? type) => walletTypes
      .firstWhere((t) => t.key == type, orElse: () => walletTypes.last)
      .label;

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WalletState>();
    final wallets = ws.wallets;
    int activeIdx = wallets.indexWhere((w) => w['id'] == ws.activeWalletId);
    if (activeIdx < 0) activeIdx = 0;
    _pageCtrl ??= PageController(viewportFraction: 0.92, initialPage: activeIdx);

    return Scaffold(
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadData,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    // ---- HEADER ----
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          GestureDetector(
                            onTap: widget.onOpenProfile,
                            child: ProfileAvatar(
                              photoPath: _photoPath,
                              radius: 22,
                              backgroundColor: AppColors.border,
                              iconColor: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text('Hi, $_userName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ---- ANNOUNCEMENT (from the admin, if any) ----
                    const AnnouncementBanner(),
                    const SizedBox(height: 6),

                    // ---- AVAILABLE FUNDS ----
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Text('Available funds',
                              style: TextStyle(
                                  color: AppColors.textMuted, fontSize: 14)),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(_money(_total),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w700)),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              _hidden ? Icons.visibility_off : Icons.visibility,
                              size: 20,
                              color: AppColors.textMuted,
                            ),
                            onPressed: () => setState(() => _hidden = !_hidden),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // ---- WALLET CARDS (swipe) ----
                    SizedBox(
                      height: 204,
                      child: PageView.builder(
                        controller: _pageCtrl,
                        itemCount: wallets.length,
                        onPageChanged: (i) {
                          if (i >= 0 && i < wallets.length) {
                            context
                                .read<WalletState>()
                                .select(wallets[i]['id'] as int);
                          }
                        },
                        itemBuilder: (context, i) {
                          final w = wallets[i];
                          final s = _stats[w['id'] as int];
                          final design = (w['design'] as String?) ?? 'obsidian';
                          final image = w['imagePath'] as String?;
                          final fg = WalletCardView.fgFor(design, image);
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                            child: GestureDetector(
                              onTap: _openWalletManager,
                              child: WalletCardView(
                                title: w['name'] as String,
                                subtitle: _typeLabel(w['type'] as String?),
                                bigText: _money(s?.balance ?? 0),
                                bankKey: w['bank'] as String?,
                                icon: walletIcon(w['type'] as String?),
                                designKey: design,
                                imagePath: image,
                                height: 186,
                                footer: Row(
                                  children: [
                                    Expanded(
                                      child: _statCol('Income this month',
                                          s?.income ?? 0, fg),
                                    ),
                                    Container(
                                        width: 1,
                                        height: 28,
                                        color: fg.withValues(alpha: 0.25)),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: _statCol('Spent this month',
                                          s?.spent ?? 0, fg),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    // ---- PAGE DOTS + NEW WALLET ----
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (int i = 0; i < wallets.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == activeIdx ? 22 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == activeIdx
                                  ? Colors.black
                                  : AppColors.textFaint,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: _openNewWallet,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.textFaint),
                            ),
                            child: Icon(Icons.add,
                                size: 14, color: AppColors.textMuted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // ---- SHORTCUTS ----
                    Row(
                      children: [
                        Expanded(
                            child: _shortcut(
                                Icons.document_scanner_outlined, 'Receipts', _openScan)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _shortcut(
                                Icons.flag_outlined, 'Goals', _openGoals)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _shortcut(Icons.event_repeat_outlined, 'Loans',
                                _openLoans)),
                        const SizedBox(width: 10),
                        Expanded(
                            child: _shortcut(Icons.auto_awesome, 'AI Coach',
                                widget.onOpenAI)),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // ---- RECENT ----
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('Recent in ${ws.activeWalletName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700)),
                              ),
                              if (widget.onSeeAll != null)
                                GestureDetector(
                                  onTap: widget.onSeeAll,
                                  child: Text('See all',
                                      style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 14)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (_transactions.isEmpty)
                            Center(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 24),
                                child: Column(
                                  children: [
                                    Text('No transactions for this wallet yet.',
                                        style: TextStyle(
                                            fontSize: 16,
                                            color: AppColors.textMuted)),
                                    const SizedBox(height: 4),
                                    Text('Tap + to add one or scan a receipt.',
                                        style: TextStyle(
                                            fontSize: 13,
                                            color: AppColors.textFaint)),
                                  ],
                                ),
                              ),
                            ),
                          ..._transactions
                              .take(5)
                              .map((tx) => _buildTransactionTile(tx)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ---- TIP OF THE DAY ----
                    const LearnTeaser(),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _statCol(String label, double value, Color fg) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: fg.withValues(alpha: 0.7), fontSize: 11)),
        const SizedBox(height: 2),
        Text(_money(value),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: fg, fontWeight: FontWeight.w700, fontSize: 14)),
      ],
    );
  }

  Widget _shortcut(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, size: 22, color: AppColors.accent),
            const SizedBox(height: 6),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionTile(Map<String, dynamic> tx) {
    final amt = (tx['amount'] as num).toDouble();
    final isIncome = amt > 0;
    final isScanned = tx['isScanned'] == 1;
    final catItem = getCategory(tx['category'] ?? '', income: isIncome);

    return GestureDetector(
      onTap: () async {
        final res = await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: AppColors.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (context) => EditTransactionSheet(tx: tx),
        );
        if (res == true) _loadData();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: catItem.color.withValues(alpha: 0.15),
              child: Icon(catItem.icon, color: catItem.color, size: 20),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          tx['title'] ?? '',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (isScanned) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                              color: AppColors.success,
                              borderRadius: BorderRadius.circular(5)),
                          child: Text('AI SCAN',
                              style: TextStyle(
                                  color: AppColors.onAccent,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold)),
                        )
                      ]
                    ],
                  ),
                  Text(
                    [
                      tx['category'] ?? '',
                      getPaymentMethod(tx['paymentMethod']?.toString())?.label,
                    ].whereType<String>().join(' · '),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Text(
              '${isIncome ? '+' : ''} RM ${amt.abs().toStringAsFixed(2)}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: isIncome ? AppColors.success : AppColors.danger,
              ),
            ),
          ],
        ),
      ),
    );
  }
}