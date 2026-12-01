import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../services/gemini_service.dart';
import '../services/receipt_storage.dart';
import '../models/database_helper.dart';
import '../models/wallet_state.dart';
import '../widgets/receipt_view.dart';
import '../widgets/transaction_form.dart';
import '../theme/app_theme.dart';

const _brand = AppColors.accent;

enum _ScanStatus { idle, scanning, success, failed }

class ScanReceiptPage extends StatefulWidget {
  const ScanReceiptPage({super.key});
  @override
  State<ScanReceiptPage> createState() => _ScanReceiptPageState();
}

class _ScanReceiptPageState extends State<ScanReceiptPage> {
  File? _image;
  _ScanStatus _status = _ScanStatus.idle;
  Map<String, dynamic>? _aiDraft;
  int _draftVersion = 0;
  bool _saving = false;

  bool get _isScanning => _status == _ScanStatus.scanning;

  Future<void> _pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 70,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (picked == null) return;
    setState(() => _image = File(picked.path));
    await _scanImage();
  }

  Future<void> _scanImage() async {
    final image = _image;
    if (image == null || _isScanning) return;
    setState(() {
      _status = _ScanStatus.scanning;
      _aiDraft = null;
    });

    final result = await GeminiService().scanReceipt(image);

    if (!mounted) return;
    setState(() {
      if (result != null) {
        _status = _ScanStatus.success;
        _draftVersion++;
        _aiDraft = {
          'title': result['title'],
          'amount': -(result['amount'] as num).toDouble(),
          'category': result['category'],
          'date': DateTime.now().toIso8601String(),
          'isScanned': 1,
          'note': '',
          'account': 'Default',
          'wallet_id': context.read<WalletState>().activeWalletId,
        };
      } else {
        _status = _ScanStatus.failed;
      }
    });
  }

  /// Saves the transaction. The receipt photo is copied into app storage only
  /// now, so cancelled scans don't leave stray files behind.
  Future<void> _save(Map<String, dynamic> tx) async {
    if (_saving) return;
    setState(() => _saving = true);

    String? receiptPath;
    if (_image != null) {
      receiptPath = await ReceiptStorage.save(_image!);
    }

    await DatabaseHelper().insertTransaction({
      ...tx,
      'receiptPath': receiptPath,
    });

    if (!mounted) return;
    if (_image != null && receiptPath == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Transaction saved, but the receipt photo could not be kept.')));
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final activeWallet = context.read<WalletState>().activeWalletId;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Receipt',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _preview(),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _sourceButton(
                    icon: Icons.camera_alt_outlined,
                    label: _image == null ? 'Take photo' : 'Retake',
                    filled: true,
                    onTap: () => _pickImage(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _sourceButton(
                    icon: Icons.photo_library_outlined,
                    label: 'Gallery',
                    filled: false,
                    onTap: () => _pickImage(ImageSource.gallery),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _statusBanner(),
            const SizedBox(height: 20),
            const Text('Confirm details',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
              _image == null
                  ? 'Scan a receipt to fill these in, or type them yourself.'
                  : 'The receipt photo will be saved with this transaction.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            AbsorbPointer(
              absorbing: _isScanning || _saving,
              child: Opacity(
                opacity: _isScanning ? 0.5 : 1,
                child: TransactionForm(
                  key: ValueKey(_draftVersion),
                  initial: _aiDraft,
                  initialIsIncome: false,
                  defaultWalletId: activeWallet,
                  onSave: _save,
                  onCancel: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------

  Widget _preview() {
    final img = _image;
    if (img == null) {
      return GestureDetector(
        onTap: () => _pickImage(ImageSource.camera),
        child: Container(
          height: 210,
          width: double.infinity,
          decoration: BoxDecoration(
            color: _brand.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _brand.withValues(alpha: 0.25), width: 1.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: _brand.withValues(alpha: 0.12),
                child: const Icon(Icons.document_scanner_outlined,
                    color: _brand, size: 30),
              ),
              const SizedBox(height: 12),
              const Text('Snap your receipt',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              const SizedBox(height: 4),
              Text('AI reads the shop, amount and category',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        ReceiptThumbnail(path: img.path, height: 240),
        if (_isScanning)
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: Colors.black.withValues(alpha: 0.55),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 3),
                    ),
                    SizedBox(height: 12),
                    Text('Reading your receipt…',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sourceButton({
    required IconData icon,
    required String label,
    required bool filled,
    required VoidCallback onTap,
  }) {
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    const pad = EdgeInsets.symmetric(vertical: 14);
    final onPressed = _isScanning || _saving ? null : onTap;
    return filled
        ? FilledButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 20),
            label: Text(label),
            style: FilledButton.styleFrom(
                backgroundColor: _brand, shape: shape, padding: pad),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 20),
            label: Text(label),
            style: OutlinedButton.styleFrom(
                foregroundColor: _brand,
                side: const BorderSide(color: _brand),
                shape: shape,
                padding: pad),
          );
  }

  Widget _statusBanner() {
    switch (_status) {
      case _ScanStatus.idle:
      case _ScanStatus.scanning:
        return const SizedBox.shrink();
      case _ScanStatus.success:
        return _banner(
          color: _brand,
          icon: Icons.auto_awesome,
          text: 'Details filled in by AI. Check them before saving.',
        );
      case _ScanStatus.failed:
        return _banner(
          color: AppColors.warning,
          icon: Icons.error_outline,
          text: "Couldn't read this receipt. Retry, or enter the details "
              'yourself. The photo will still be saved.',
          action: TextButton(onPressed: _scanImage, child: const Text('Retry')),
        );
    }
  }

  Widget _banner({
    required Color color,
    required IconData icon,
    required String text,
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 12.5)),
          ),
          ?action,
        ],
      ),
    );
  }
}
