import 'package:flutter/material.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';

/// Lets the user point the app at another admin server without rebuilding it,
/// for example the computer's Wi-Fi address when the app runs on a real phone.
Future<void> showServerAddressDialog(BuildContext context, {Cloud? cloud}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ServerAddressDialog(cloud: cloud ?? Cloud.instance),
  );
}

class _ServerAddressDialog extends StatefulWidget {
  const _ServerAddressDialog({required this.cloud});
  final Cloud cloud;

  @override
  State<_ServerAddressDialog> createState() => _ServerAddressDialogState();
}

class _ServerAddressDialogState extends State<_ServerAddressDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.cloud.baseUrl);
  bool _busy = false;
  String? _message;
  bool _good = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _say(String text, {required bool good}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _good = good;
    });
  }

  bool get _typedOk => Cloud.isValidUrl(_ctrl.text);

  Future<void> _test() async {
    if (!_typedOk) return _say('Type an address that starts with http:// or https://', good: false);
    setState(() => _busy = true);
    final ok = await widget.cloud.ping(_ctrl.text);
    if (!mounted) return;
    setState(() => _busy = false);
    _say(
      ok
          ? 'Connected. The server answered.'
          : 'No answer. Check the address, that the phone is on the same Wi-Fi, and the firewall.',
      good: ok,
    );
  }

  Future<void> _save() async {
    if (!_typedOk) return _say('Type an address that starts with http:// or https://', good: false);
    setState(() => _busy = true);
    await widget.cloud.setBaseUrl(_ctrl.text);
    final ok = await widget.cloud.refresh();
    if (!mounted) return;
    setState(() => _busy = false);
    _say(
      ok ? 'Saved. Connected.' : 'Saved, but the server did not answer yet.',
      good: ok,
    );
  }

  Future<void> _reset() async {
    setState(() => _busy = true);
    await widget.cloud.setBaseUrl('');
    _ctrl.text = widget.cloud.baseUrl;
    await widget.cloud.refresh();
    if (!mounted) return;
    setState(() => _busy = false);
    _say('Back to the address this app was built with.', good: true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Server address'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Emulator: http://10.0.2.2/FYP1/admin/api\n'
              'Real phone: http://<computer Wi-Fi IP>/FYP1/admin/api',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              enabled: !_busy,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'API address',
                hintText: 'http://192.168.1.10/FYP1/admin/api',
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: TextStyle(
                  fontSize: 13,
                  color: _good ? Colors.green.shade700 : Colors.red.shade700,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy || !widget.cloud.usingCustomUrl ? null : _reset,
          child: const Text('Reset'),
        ),
        TextButton(onPressed: _busy ? null : _test, child: const Text('Test')),
        TextButton(onPressed: _busy ? null : _save, child: const Text('Save')),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
