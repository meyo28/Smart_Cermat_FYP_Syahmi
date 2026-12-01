import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/wallet_state.dart';
import '../widgets/transaction_form.dart';

class AddTransactionSheet extends StatelessWidget {
  const AddTransactionSheet({super.key});

  Future<void> _save(BuildContext context, Map<String, dynamic> tx) async {
    await DatabaseHelper().insertTransaction(tx);
    if (context.mounted) Navigator.pop(context, true);
  }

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
            const Text('Add Transaction',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            TransactionForm(
              defaultWalletId: activeWallet,
              onSave: (tx) => _save(context, tx),
              onCancel: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
