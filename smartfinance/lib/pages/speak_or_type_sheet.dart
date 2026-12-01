import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/database_helper.dart';
import '../models/wallet_state.dart';
import '../services/quick_entry.dart';
import '../widgets/transaction_form.dart';
import '../theme/app_theme.dart';

const _brand = AppColors.accent;

enum _QuickStatus { idle, listening, parsing, filledByAi, filledOffline, failed }

class SpeakOrTypeSheet extends StatefulWidget {
  const SpeakOrTypeSheet({super.key});

  @override
  State<SpeakOrTypeSheet> createState() => _SpeakOrTypeSheetState();
}

class _SpeakOrTypeSheetState extends State<SpeakOrTypeSheet> {
  final _quickCtrl = TextEditingController();
  final _speech = SpeechToText();

  bool _speechReady = false;
  bool _useMalay = true;
  String? _malayLocale;
  String? _englishLocale;
  double _soundLevel = 0;

  _QuickStatus _status = _QuickStatus.idle;
  String? _error;
  Map<String, dynamic>? _draft;
  bool _draftIsIncome = false;
  int _draftVersion = 0;

  @override
  void dispose() {
    _speech.cancel();
    _quickCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Voice
  // ---------------------------------------------------------------------------

  /// Asks for the mic permission the first time only.
  Future<bool> _initSpeech() async {
    if (_speechReady) return true;
    final ok = await _speech.initialize(
      onError: _onSpeechError,
      onStatus: (s) {
        if ((s == 'done' || s == 'notListening') &&
            _status == _QuickStatus.listening &&
            mounted) {
          // Stopped without a final result (e.g. silence): go back to idle.
          setState(() => _status = _QuickStatus.idle);
        }
      },
    );
    if (!ok) return false;

    final locales = await _speech.locales();
    String? find(bool Function(String id) test) {
      for (final l in locales) {
        if (test(l.localeId.toLowerCase().replaceAll('-', '_'))) {
          return l.localeId;
        }
      }
      return null;
    }

    _malayLocale = find((id) => id == 'ms_my') ?? find((id) => id.startsWith('ms'));
    _englishLocale = find((id) => id == 'en_my') ??
        find((id) => id == 'en_us') ??
        find((id) => id.startsWith('en'));
    if (_malayLocale == null) _useMalay = false;
    _speechReady = true;
    return true;
  }

  Future<void> _toggleListening() async {
    if (_speech.isListening) {
      await _speech.stop();
      return;
    }
    FocusScope.of(context).unfocus();

    if (!await _initSpeech()) {
      if (!mounted) return;
      setState(() {
        _status = _QuickStatus.failed;
        _error = 'Voice input is unavailable. Allow microphone access in '
            'Settings, or type instead.';
      });
      return;
    }

    setState(() {
      _status = _QuickStatus.listening;
      _error = null;
      _quickCtrl.clear();
    });

    await _speech.listen(
      onResult: _onSpeechResult,
      onSoundLevelChange: (level) {
        if (mounted) setState(() => _soundLevel = level);
      },
      listenOptions: SpeechListenOptions(
        localeId: _useMalay ? _malayLocale : _englishLocale,
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  void _onSpeechResult(SpeechRecognitionResult r) {
    if (!mounted) return;
    setState(() {
      _quickCtrl.text = r.recognizedWords;
      _quickCtrl.selection =
          TextSelection.collapsed(offset: _quickCtrl.text.length);
    });
    if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
      _parse();
    }
  }

  void _onSpeechError(SpeechRecognitionError e) {
    if (!mounted) return;
    final noSpeech =
        e.errorMsg == 'error_no_match' || e.errorMsg == 'error_speech_timeout';
    setState(() {
      _status = _QuickStatus.failed;
      _error = noSpeech
          ? "Didn't catch that. Tap the mic and try again."
          : 'Voice input error (${e.errorMsg}). You can type instead.';
    });
  }

  // ---------------------------------------------------------------------------
  // Parse -> fill the form
  // ---------------------------------------------------------------------------

  Future<void> _parse() async {
    final text = _quickCtrl.text.trim();
    if (text.isEmpty || _status == _QuickStatus.parsing) return;
    FocusScope.of(context).unfocus();

    final ws = context.read<WalletState>();
    final wallets = ws.wallets;
    setState(() {
      _status = _QuickStatus.parsing;
      _error = null;
    });

    final res = await QuickEntry.parse(
      text,
      walletNames: wallets.map((w) => (w['name'] ?? '').toString()).toList(),
    );
    if (!mounted) return;

    if (res == null) {
      setState(() {
        _status = _QuickStatus.failed;
        _error = "Couldn't find an amount. Try something like "
            '"makan nasi lemak 8 ringgit".';
      });
      return;
    }

    int? walletId = ws.activeWalletId;
    if (res.walletName != null) {
      final match = wallets.where((w) => w['name'] == res.walletName);
      if (match.isNotEmpty) walletId = match.first['id'] as int;
    }

    setState(() {
      _draftIsIncome = res.isIncome;
      _draft = {
        'title': res.title,
        'amount': res.isIncome ? res.amount : -res.amount,
        'category': res.category,
        'date': res.date.toIso8601String(),
        'isScanned': 0,
        'note': res.note,
        'paymentMethod': res.paymentMethod,
        'account': 'Default',
        'wallet_id': walletId,
      };
      _draftVersion++;
      _status =
          res.byAi ? _QuickStatus.filledByAi : _QuickStatus.filledOffline;
    });
  }

  Future<void> _save(Map<String, dynamic> tx) async {
    await DatabaseHelper().insertTransaction(tx);
    if (mounted) Navigator.pop(context, true);
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final activeWallet = context.read<WalletState>().activeWalletId;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 20,
        right: 20,
        top: 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Speak or Type',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            _quickEntryCard(),
            // The form only appears once a note has been understood, so the
            // user can check and fix it before saving.
            if (_draft != null) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: Divider(color: AppColors.border)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      'check & save',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                  ),
                  Expanded(child: Divider(color: AppColors.border)),
                ],
              ),
              const SizedBox(height: 14),
              TransactionForm(
                key: ValueKey(_draftVersion),
                initial: _draft,
                initialIsIncome: _draftIsIncome,
                defaultWalletId: activeWallet,
                onSave: _save,
                onCancel: () => Navigator.pop(context),
              ),
            ] else
              const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _quickEntryCard() {
    final listening = _status == _QuickStatus.listening;
    final parsing = _status == _QuickStatus.parsing;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: _brand.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _brand.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: _brand, size: 18),
              const SizedBox(width: 6),
              const Text('Speak or Type',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const Spacer(),
              _languageToggle(),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _quickCtrl,
                  enabled: !listening && !parsing,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _parse(),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: listening
                        ? 'Listening…'
                        : 'e.g. makan nasi lemak 8 ringgit',
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.surfaceHigh,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 13),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _micButton(listening),
              const SizedBox(width: 8),
              _sendButton(parsing),
            ],
          ),
          _statusLine(),
        ],
      ),
    );
  }

  Widget _languageToggle() {
    Widget pill(String label, bool malay) {
      final sel = _useMalay == malay;
      return GestureDetector(
        onTap: _status == _QuickStatus.listening
            ? null
            : () => setState(() => _useMalay = malay),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: sel ? _brand : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: sel ? AppColors.onAccent : AppColors.textMuted)),
        ),
      );
    }

    return Tooltip(
      message: 'Voice language',
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [pill('BM', true), pill('EN', false)],
        ),
      ),
    );
  }

  Widget _micButton(bool listening) {
    // Ring grows with the voice level while listening (level is roughly -2..10).
    final ring = listening ? (_soundLevel.clamp(0, 10) * 1.2) : 0.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: EdgeInsets.all(ring / 2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: listening
            ? AppColors.danger.withValues(alpha: 0.15)
            : Colors.transparent,
      ),
      child: Material(
        color: listening ? AppColors.danger : AppColors.surfaceTop,
        shape: const CircleBorder(),
        elevation: listening ? 0 : 1,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _status == _QuickStatus.parsing ? null : _toggleListening,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(listening ? Icons.stop : Icons.mic,
                color: listening ? Colors.white : _brand),
          ),
        ),
      ),
    );
  }

  Widget _sendButton(bool parsing) {
    final enabled = _quickCtrl.text.trim().isNotEmpty &&
        !parsing &&
        _status != _QuickStatus.listening;
    return Material(
      color: enabled ? _brand : AppColors.border,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? _parse : null,
        child: SizedBox(
          width: 46,
          height: 46,
          child: parsing
              ? const Padding(
                  padding: EdgeInsets.all(13),
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: AppColors.onAccent),
                )
              : const Icon(Icons.arrow_forward, color: AppColors.onAccent),
        ),
      ),
    );
  }

  Widget _statusLine() {
    final (IconData? icon, Color color, String? text) = switch (_status) {
      _QuickStatus.idle => (
          null,
          AppColors.textMuted,
          'Tap the mic and say it, or type it like a chat message.'
        ),
      _QuickStatus.listening => (
          Icons.graphic_eq,
          AppColors.danger,
          _useMalay
              ? 'Listening… cuba: "grab pergi kelas 12 ringgit"'
              : 'Listening… try: "lunch at mamak 9 ringgit"'
        ),
      _QuickStatus.parsing => (
          Icons.auto_awesome,
          _brand,
          'Understanding your note…'
        ),
      _QuickStatus.filledByAi => (
          Icons.check_circle,
          _brand,
          'Filled in by AI. Check the details below, then save.'
        ),
      _QuickStatus.filledOffline => (
          Icons.info_outline,
          AppColors.warning,
          'AI is unavailable, so this is a basic guess. Check the category '
              'and title before saving.'
        ),
      _QuickStatus.failed => (Icons.error_outline, AppColors.danger, _error),
    };
    if (text == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 12, color: color)),
          ),
        ],
      ),
    );
  }
}
