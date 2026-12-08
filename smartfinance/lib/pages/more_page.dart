import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/database_helper.dart';
import '../models/wallet_state.dart';
import '../services/auth_service.dart';
import '../services/loan_reminders.dart';
import '../widgets/profile_avatar.dart';
import '../services/cloud.dart';
import 'appearance_sheet.dart';
import 'delete_account_dialog.dart';
import 'feedback_sheet.dart';
import 'learn_page.dart';
import 'profile_page.dart';
import 'server_address_dialog.dart';
import 'budget_page.dart';
import 'goal_page.dart';
import 'wallets_page.dart';
import '../main.dart';
import 'loan_calculator_page.dart';
import '../theme/app_theme.dart';

class MorePage extends StatefulWidget {
  const MorePage({super.key});
  @override
  State<MorePage> createState() => MorePageState();
}

class MorePageState extends State<MorePage> {
  Map<String, dynamic>? _profile;
  String? _username;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Re-reads the profile (called when this tab is selected).
  Future<void> reload() => _load();

  Future<void> _load() async {
    final p = await DatabaseHelper().getProfile();
    final u = await AuthService().currentDisplayName();
    if (!mounted) return;
    setState(() {
      _profile = p;
      _username = u;
    });
  }

  /// Profile name if set, otherwise the logged-in username.
  String _displayName(String fallback) {
    final name = (_profile?['name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) return name;
    return _username ?? fallback;
  }

  // ---------- PDF EXPORT WITH MONTH PICKER ----------
  Future<void> _exportMonthlyPdfStatement() async {
    final picked = await _pickMonth();
    if (picked == null) return;
    await _generatePdf(picked);
  }

  Future<DateTime?> _pickMonth() async {
    final now = DateTime.now();
    final months = <DateTime>[
      for (int i = 0; i < 24; i++) DateTime(now.year, now.month - i, 1),
    ];

    return showDialog<DateTime>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Select Month'),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: months.length,
            itemBuilder: (context, i) {
              final m = months[i];
              final label = _monthLabel(m);
              final isCurrent = m.year == now.year && m.month == now.month;
              return ListTile(
                leading: Icon(Icons.calendar_month,
                    color: AppColors.accent),
                title: Text(label,
                    style: const TextStyle(fontWeight: FontWeight.w500)),
                trailing: isCurrent
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                            color: AppColors.accentSoft,
                            borderRadius: BorderRadius.circular(6)),
                        child: Text('CURRENT',
                            style: TextStyle(
                                fontSize: 9,
                                color: AppColors.accent,
                                fontWeight: FontWeight.bold)),
                      )
                    : null,
                onTap: () => Navigator.pop(dialogCtx, m),
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel')),
        ],
      ),
    );
  }

  String _monthLabel(DateTime m) {
    const names = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    return '${names[m.month - 1]} ${m.year}';
  }

  Future<void> _generatePdf(DateTime month) async {
    final messenger = ScaffoldMessenger.of(context);
    final ws = context.read<WalletState>();

    // PDF follows the active wallet (or all wallets when All is selected).
    final txs = await DatabaseHelper()
        .getTransactionsForMonth(month, walletId: ws.activeWalletId);
    final walletLabel = ws.activeWalletName;

    if (txs.isEmpty) {
      messenger.showSnackBar(SnackBar(
          content: Text(
              'No transactions found for ${_monthLabel(month)} in $walletLabel. Nothing to export.')));
      return;
    }

    final pdf = pw.Document();
    final userName = _displayName('Valued User');
    double totalIncome = 0;
    double totalExpense = 0;

    for (var tx in txs) {
      final amt = (tx['amount'] as num).toDouble();
      if (amt > 0) totalIncome += amt;
      if (amt < 0) totalExpense += amt.abs();
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('SmartCermat Financial Statement',
                  style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.teal)),
              pw.Text(_monthLabel(month),
                  style:
                      pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
            ],
          ),
          pw.Divider(thickness: 2, color: PdfColors.teal),
          pw.SizedBox(height: 10),
          pw.Text('Account Holder: $userName',
              style: pw.TextStyle(
                  fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.Text('Statement Period: ${_monthLabel(month)}',
              style:
                  const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          pw.Text('Wallet: $walletLabel',
              style:
                  const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          pw.SizedBox(height: 10),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Total Income: RM ${totalIncome.toStringAsFixed(2)}',
                  style: pw.TextStyle(color: PdfColors.green)),
              pw.Text('Total Expense: RM ${totalExpense.toStringAsFixed(2)}',
                  style: pw.TextStyle(color: PdfColors.red)),
              pw.Text(
                  'Net Savings: RM ${(totalIncome - totalExpense).toStringAsFixed(2)}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.SizedBox(height: 15),
          pw.Text('Transaction Breakdown',
              style:
                  pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 5),
          pw.TableHelper.fromTextArray(
            headers: ['Date', 'Title', 'Category', 'Amount (RM)'],
            data: txs.map((tx) {
              final amt = (tx['amount'] as num).toDouble();
              return [
                tx['date'].toString().split('T')[0],
                tx['title'] ?? '',
                tx['category'] ?? '',
                '${amt > 0 ? '+' : ''}${amt.toStringAsFixed(2)}'
              ];
            }).toList(),
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal),
            rowDecoration: const pw.BoxDecoration(
                border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.grey300))),
          ),
        ],
      ),
    );

    try {
      final safeWallet = walletLabel.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      await Printing.sharePdf(
          bytes: await pdf.save(),
          filename:
              'SmartCermat_${safeWallet}_${month.year}_${month.month.toString().padLeft(2, '0')}.pdf');
    } catch (e) {
      messenger
          .showSnackBar(SnackBar(content: Text('PDF export failed: $e')));
    }
  }

  void _showInfoDialog(String title, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
            'You can log back in anytime. Your data will remain on this device.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text('Log Out', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await AuthService().logout();
    await _returnToLogin();
  }

  Future<void> _deleteAccount() async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const DeleteAccountDialog(),
    );
    if (deleted == true) await _returnToLogin();
  }

  /// After logging out or deleting the account: back to the login screen.
  Future<void> _returnToLogin() async {
    // Reminders belong to this account; don't leave them for the next login.
    await LoanReminders.cancelAll();
    await DatabaseHelper().clearUser();
    if (!mounted) return;

    // Reset active wallet selection so next login starts fresh.
    context.read<WalletState>().select(null);

    // Restart the whole app tree so RootGate re-checks the session.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => SmartCermatApp()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayName = _displayName('Guest User');
    final income = (_profile?['monthlyIncome'] as num?)?.toDouble() ?? 0;

    return Scaffold(
      appBar: AppBar(
          title: const Text('More Settings',
              style: TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.transparent,
          elevation: 0),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              ProfileAvatar(
                  photoPath: _profile?['photoPath'] as String?, radius: 30),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    Text(
                        income > 0
                            ? 'Monthly income · RM${income.toStringAsFixed(0)}'
                            : 'Set your monthly income',
                        style: TextStyle(
                            color: AppColors.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              TextButton(
                onPressed: () async {
                  await Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const ProfilePage()));
                  // Always reload: the photo is saved without pressing Save.
                  if (mounted) _load();
                },
                child: const Text('Edit'),
              ),
            ],
          ),
          const SizedBox(height: 20),

          _buildMenuTile(
            Icons.palette_outlined,
            'Appearance',
            'Theme and accent colour',
            onTap: () => showAppearanceSheet(context),
          ),
          _buildMenuTile(
            Icons.menu_book_outlined,
            'Learn',
            'Short reads on money, BNPL and scams',
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const LearnPage())),
          ),

          // ---- NEW: My Wallets ----
          _buildMenuTile(
            Icons.account_balance_wallet,
            'My Wallets',
            'Manage bank accounts & e-wallets',
            onTap: () async {
              // Read before the await so no BuildContext is used after it.
              final walletState = context.read<WalletState>();
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const WalletManagerPage()));
              if (mounted) {
                await walletState.refreshAfterWalletChange();
                _load();
              }
            },
          ),

          _buildMenuTile(
              Icons.savings,
              'Monthly Budgets',
              'Set spending limits & get alerted',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const BudgetPage()))),
          _buildMenuTile(
              Icons.flag,
              'Savings Goals',
              'Lock funds & schedule goals',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const GoalPage()))),
           _buildMenuTile(
              Icons.calculate,
              'Loan Calculator',
              'Car & home loans: flat vs reducing rate',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const LoanCalculatorPage()))),
          _buildMenuTile(
              Icons.picture_as_pdf,
              'Export PDF Bank Statement',
              'Choose a month and generate a formatted report',
              onTap: _exportMonthlyPdfStatement),
          _buildMenuTile(
              Icons.security,
              'Data & Privacy',
              'PDPA 2010 compliance details',
              onTap: () => _showInfoDialog(
                    'Data & Privacy',
                    'SmartCermat complies with Personal Data Protection Act (PDPA) 2010. '
                        'Your accounts, transactions, budgets, loans and photos stay on this phone.\n\n'
                        'Only these things ever leave it:\n'
                        '- AI features, only when you use them, send data to Google\'s Gemini AI '
                        'through the SmartCermat server: Speak or Type sends what you say or type, '
                        'Scan Receipt sends the receipt photo, and AI Coach sends your question with '
                        'the transactions of the wallet you are viewing and a summary of your loan '
                        'and BNPL plans. The server does not save what you send or what the AI '
                        'answers. It only counts requests to keep usage fair.\n'
                        '- Feedback you choose to send is stored without your name or account.\n'
                        '- The app downloads articles, announcements and loan settings. Nothing '
                        'about you is sent for that.\n\n'
                        'A random install code (not tied to you) is used only to limit requests '
                        'and to tell feedback from different phones apart.',
                  )),
          // For demos and testing only: a Play Store user has no reason to
          // point the app at another server.
          if (!kReleaseMode && Cloud.instance.hasToken)
            _buildMenuTile(
              Icons.dns_outlined,
              'Server address',
              'Change where the app finds the admin server',
              onTap: () async {
                await showServerAddressDialog(context);
                if (mounted) setState(() {});
              },
            ),
          if (Cloud.instance.enabled)
            _buildMenuTile(
              Icons.chat_bubble_outline,
              'Send feedback',
              'Report a problem or suggest an idea',
              onTap: () => showFeedbackSheet(context),
            ),
          _buildMenuTile(
            Icons.info_outline,
            'About SmartCermat',
            'UTeM FYP · Developed by Khairin',
            onTap: () => _showInfoDialog(
              'About SmartCermat',
              'SmartCermat is a Smart Personal Financial Management Application built for Malaysian Youth.\n\n'
                  'Final Year Project (FYP)\nUniversiti Teknikal Malaysia Melaka (UTeM)',
            ),
          ),
          const SizedBox(height: 8),
          _buildMenuTile(
            Icons.logout,
            'Log Out',
            'Sign out of your SmartCermat account',
            onTap: _logout,
          ),
          _buildMenuTile(
            Icons.delete_forever_outlined,
            'Delete Account',
            'Permanently erase this account and its data',
            onTap: _deleteAccount,
            danger: true,
          ),
        ],
      ),
    );
  }

  Widget _buildMenuTile(IconData icon, String title, String subtitle,
      {VoidCallback? onTap, bool danger = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border)),
      child: ListTile(
        leading: Icon(icon, color: danger ? AppColors.danger : AppColors.accent),
        title: Text(title,
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: danger ? AppColors.danger : null)),
        subtitle: Text(subtitle,
            style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        trailing: Icon(Icons.chevron_right, color: AppColors.textMuted),
        onTap: onTap,
      ),
    );
  }
}