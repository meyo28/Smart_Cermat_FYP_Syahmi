import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Asks for the password (or, for a Google account, to choose the Google
/// account again), then deletes the logged-in account and all its data from
/// this phone. Pops true once the account is gone.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  bool? _google; // null while loading
  String? _error;

  @override
  void initState() {
    super.initState();
    AuthService().isGoogleAccount().then((g) {
      if (mounted) setState(() => _google = g);
    });
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final google = _google ?? false;
    if (!google && _password.text.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await AuthService()
        .deleteAccount(password: google ? null : _password.text);
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'This permanently deletes your account and everything in it from '
                'this phone: wallets, transactions, budgets, goals, loans, receipt '
                'photos and your profile. It cannot be undone.'),
            const SizedBox(height: 16),
            if (_google == false)
              TextField(
                controller: _password,
                obscureText: true,
                enabled: !_busy,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Password',
                  errorText: _error,
                ),
                onSubmitted: (_) => _delete(),
              )
            else if (_google == true) ...[
              const Text('To confirm, choose your Google account again.'),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: AppColors.danger)),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _busy || _google == null ? null : _delete,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Text(_google == true ? 'Confirm with Google' : 'Delete',
                  style: TextStyle(color: AppColors.danger)),
        ),
      ],
    );
  }
}
