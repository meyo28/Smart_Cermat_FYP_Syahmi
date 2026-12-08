import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/loan.dart';
import '../models/wallet_state.dart';
import '../services/gemini_service.dart';
import '../services/offline_coach.dart';
import '../theme/app_theme.dart';

class AIPage extends StatefulWidget {
  const AIPage({super.key});
  @override
  State<AIPage> createState() => _AIPageState();
}

class _AIPageState extends State<AIPage> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Map<String, dynamic>> _messages = [
    {
      'role': 'ai',
      'text': 'Hi! Ask me about your spending in English or Bahasa Malaysia.',
      'dataUsed': null,
      'limitations': null
    }
  ];
  bool _isLoading = false;
  late final bool _configured = GeminiService().isConfigured;

  void _sendMessage([String? preset]) async {
    final query = (preset ?? _controller.text).trim();
    if (query.isEmpty) return;

    setState(() {
      _messages.add({'role': 'user', 'text': query});
      _isLoading = true;
    });
    _controller.clear();
    _scrollToBottom();

    final ws = context.read<WalletState>();
    final txs =
        await DatabaseHelper().getTransactions(walletId: ws.activeWalletId);
    final walletLabel = ws.activeWalletName;
    final scopedQuery = ws.isAllSelected
        ? query
        : '$query\n\n(Context: this is the "$walletLabel" wallet only.)';
    // Loans are not tied to one wallet, so the coach always sees all of them.
    final db = DatabaseHelper();
    final loans = await db.getLoans();
    final income = await db.getMonthlyIncomeEstimate();
    final loanSummary = loansForAi(loans, income, DateTime.now());
    final response = await GeminiService()
        .chatWithData(scopedQuery, txs, loanSummary: loanSummary);

    // No AI answer: still give a summary worked out on the phone.
    String? fallback;
    if (response == null) {
      final now = DateTime.now();
      final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      fallback = OfflineCoach.summary(
        transactions: txs,
        budgets: await db.getBudgets(monthKey, walletId: ws.activeWalletId),
        loans: loans,
        monthlyIncome: income,
        now: now,
        malay: OfflineCoach.looksMalay(query),
      );
    }
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (response != null) {
        _messages.add({
          'role': 'ai',
          'text': response['answer'],
          'dataUsed': response['dataUsed'],
          'limitations': response['limitations'],
        });
      } else {
        _messages.add({
          'role': 'ai',
          'text': fallback == null
              ? _failureMessage()
              : '${_failureMessage()}\n\n$fallback',
        });
      }
    });
    _scrollToBottom();
  }

  /// Why the AI did not answer, in words for the user.
  String _failureMessage() {
    if (!_configured) {
      return kDebugMode
          ? 'Gemini API key not configured. Run with --dart-define=GEMINI_API_KEY=...'
          : "The AI coach isn't available right now. Please try again later.";
    }
    switch (GeminiService.lastFailure) {
      case AiFailure.switchedOff:
        return 'The AI coach is switched off right now. Please try again later.';
      case AiFailure.rateLimited:
        return 'You have used a lot of AI requests this hour. Please try again a little later.';
      case AiFailure.dailyLimit:
        return 'The AI feature has reached its daily limit. Please try again tomorrow.';
      case AiFailure.notConfigured:
        return "The AI feature isn't set up on the server yet.";
      case AiFailure.unavailable:
      case AiFailure.none:
        return "Sorry, I couldn't reach the AI. Please check your connection.";
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showReasoning(Map<String, dynamic> msg) {
    final dataUsed = List<String>.from(msg['dataUsed'] ?? []);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Why did the AI say this?',
            style: TextStyle(fontSize: 18)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Data used:',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              if (dataUsed.isEmpty)
                const Text('(no specific facts cited)')
              else
                ...dataUsed.map((d) => Text('• $d')),
              const SizedBox(height: 12),
              const Text('Limitations:',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(msg['limitations'] ?? 'Unknown.'),
              const SizedBox(height: 12),
              const Text(
                  'This is educational guidance, not licensed financial advice.',
                  style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'))
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WalletState>();
    return Scaffold(
      appBar: AppBar(
          title: Text('AI · ${ws.activeWalletName}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.transparent,
          elevation: 0),
      body: Column(
        children: [
          // A hint for the developer; users get a plain message in the chat.
          if (!_configured && kDebugMode)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.12),
                border: Border(
                  bottom: BorderSide(
                      color: AppColors.warning.withValues(alpha: 0.4)),
                ),
              ),
              padding: const EdgeInsets.all(10),
              child: Text(
                  '⚠️ GEMINI_API_KEY not set. AI features will fail. '
                  'Run with --dart-define=GEMINI_API_KEY=...',
                  style: TextStyle(fontSize: 12, color: AppColors.warning)),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(20),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                return _buildChatBubble(msg, msg['role'] == 'user');
              },
            ),
          ),
          if (_isLoading)
            const Padding(
                padding: EdgeInsets.all(10),
                child: CircularProgressIndicator()),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(children: [
              _buildPromptChip('How much on food?'),
              _buildPromptChip('Berapa saya belanja bulan ini?'),
              _buildPromptChip('Analyze my spending'),
              _buildPromptChip('Am I borrowing too much?'),
              _buildPromptChip('Bila bayaran PayLater saya?'),
              _buildPromptChip('Can I afford a new BNPL plan?'),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      hintText: 'Ask anything...',
                      filled: true,
                      fillColor: AppColors.surfaceHigh,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                          borderSide: BorderSide.none),
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 20),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 10),
                CircleAvatar(
                  backgroundColor: AppColors.accent,
                  child: IconButton(
                      icon: Icon(Icons.send,
                          color: AppColors.onAccent, size: 20),
                      onPressed: _sendMessage),
                )
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildChatBubble(Map<String, dynamic> msg, bool isUser) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 5),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: isUser ? AppColors.accent : AppColors.surface,
              border: isUser
                  ? null
                  : Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Text(msg['text'],
                style: TextStyle(
                    color: isUser ? AppColors.onAccent : AppColors.text)),
          ),
          if (!isUser && msg['dataUsed'] != null)
            TextButton.icon(
              onPressed: () => _showReasoning(msg),
              icon: const Icon(Icons.info_outline, size: 16),
              label: const Text('Why did the AI say this?',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.bold)),
            ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildPromptChip(String text) {
    return GestureDetector(
      onTap: () => _sendMessage(text),
      child: Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.accent),
          borderRadius: BorderRadius.circular(20),
          color: AppColors.accentSoft,
        ),
        child: Text(text,
            style: TextStyle(
                color: AppColors.accent, fontWeight: FontWeight.w500)),
      ),
    );
  }
}