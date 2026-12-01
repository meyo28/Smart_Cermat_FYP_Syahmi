import 'package:flutter/material.dart';
import '../models/database_helper.dart';
import '../widgets/receipt_view.dart';
import '../widgets/transaction_form.dart';
import '../theme/app_theme.dart';

class EditTransactionSheet extends StatelessWidget {
  final Map<String, dynamic> tx;
  const EditTransactionSheet({super.key, required this.tx});

  Future<void> _delete(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete transaction?'),
        content: Text('"${tx['title']}" will be permanently removed. '
            'This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Delete',
                  style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );

    if (confirmed != true) return;

    await DatabaseHelper().deleteTransaction(tx['id'] as int);

    if (context.mounted) Navigator.pop(context, true);
    messenger.showSnackBar(
      const SnackBar(content: Text('Transaction deleted.')),
    );
  }

  @override
  Widget build(BuildContext context) {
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
            Row(
              children: [
                const Expanded(
                  child: Text('Edit Transaction',
                      style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  tooltip: 'Delete transaction',
                  icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                  onPressed: () => _delete(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if ((tx['receiptPath'] as String?)?.isNotEmpty ?? false) ...[
              ReceiptThumbnail(
                path: tx['receiptPath'] as String,
                height: 140,
                scannedByAi: tx['isScanned'] == 1,
              ),
              const SizedBox(height: 16),
            ],
            TransactionForm(
              initial: tx,
              initialIsIncome: (tx['amount'] as num) > 0,
              defaultWalletId: tx['wallet_id'] as int?,
              onSave: (updated) async {
                await DatabaseHelper()
                    .updateTransaction(tx['id'] as int, updated);
                if (context.mounted) Navigator.pop(context, true);
              },
              onCancel: () => Navigator.pop(context),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: () => _delete(context),
                icon: const Icon(Icons.delete_forever, color: AppColors.danger),
                label: const Text('Delete this transaction',
                    style: TextStyle(color: AppColors.danger)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}