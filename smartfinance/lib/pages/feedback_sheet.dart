import 'package:flutter/material.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';

/// Opens the feedback form. Returns true if a message was sent.
Future<bool?> showFeedbackSheet(BuildContext context, {Cloud? cloud}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FeedbackSheet(cloud: cloud),
  );
}

class FeedbackSheet extends StatefulWidget {
  /// For tests; the app uses the shared one.
  final Cloud? cloud;
  const FeedbackSheet({super.key, this.cloud});

  @override
  State<FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<FeedbackSheet> {
  static const _types = [
    ('idea', 'Idea', Icons.lightbulb_outline),
    ('bug', 'Problem', Icons.bug_report_outlined),
    ('other', 'Other', Icons.chat_bubble_outline),
  ];

  final _text = TextEditingController();
  String _type = 'idea';
  int? _rating;
  bool _sending = false;
  String? _error;

  Cloud get _cloud => widget.cloud ?? Cloud.instance;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _messageFor(FeedbackResult r) => switch (r) {
        FeedbackResult.tooShort => 'Please write a little more (at least 5 characters).',
        FeedbackResult.rateLimited =>
          'You have sent a lot of messages today. Please try again tomorrow.',
        FeedbackResult.rejected =>
          'The server could not accept that message. Please check it and try again.',
        FeedbackResult.notConfigured => "Feedback isn't available in this version of the app.",
        FeedbackResult.offline =>
          "Couldn't reach the server. Check your connection and try again.",
        FeedbackResult.sent => '',
      };

  Future<void> _send() async {
    if (_sending) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    final r = await _cloud.sendFeedback(message: _text.text, category: _type, rating: _rating);
    if (!mounted) return;
    if (r == FeedbackResult.sent) {
      navigator.pop(true);
      messenger.showSnackBar(const SnackBar(content: Text('Thank you! Your feedback was sent.')));
    } else {
      setState(() {
        _sending = false;
        _error = _messageFor(r);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Send feedback',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
              'Tell us what to fix or add. It is anonymous: no name or account is sent.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final (code, label, icon) in _types)
                  ChoiceChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(label),
                    selected: _type == code,
                    onSelected: (_) => setState(() => _type = code),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _text,
              minLines: 4,
              maxLines: 8,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'What would you like to tell us?'),
            ),
            const SizedBox(height: 6),
            Text('How do you like SmartCermat? (optional)',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 4),
            Row(
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: '$i star${i == 1 ? '' : 's'}',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      (_rating ?? 0) >= i ? Icons.star_rounded : Icons.star_outline_rounded,
                      color: (_rating ?? 0) >= i ? AppColors.warning : AppColors.textFaint,
                      size: 30,
                    ),
                    // Tapping the chosen star again clears it.
                    onPressed: () => setState(() => _rating = _rating == i ? null : i),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, size: 18, color: AppColors.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_error!,
                        style: TextStyle(color: AppColors.danger, fontSize: 13)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _sending ? null : () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _sending ? null : _send,
                    child: _sending
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.5, color: AppColors.onAccent),
                          )
                        : const Text('Send'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
