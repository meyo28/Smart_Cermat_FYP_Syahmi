import 'package:flutter/foundation.dart';
import 'database_helper.dart';

/// Holds the currently selected wallet (null = All wallets).
class WalletState extends ChangeNotifier {
  int? _activeWalletId;
  List<Map<String, dynamic>> _wallets = [];
  bool _loaded = false;

  int? get activeWalletId => _activeWalletId;
  List<Map<String, dynamic>> get wallets => _wallets;
  bool get loaded => _loaded;
  bool get isAllSelected => _activeWalletId == null;

  String get activeWalletName {
    if (_activeWalletId == null) return 'All Wallets';
    final w = _wallets.firstWhere(
      (w) => w['id'] == _activeWalletId,
      orElse: () => {'name': 'Wallet'},
    );
    return (w['name'] as String?) ?? 'Wallet';
  }

  Future<void> load() async {
    _wallets = await DatabaseHelper().getWallets();
    if (_wallets.isNotEmpty && _activeWalletId == null) {
      // default to first wallet on first load
      _activeWalletId = _wallets.first['id'] as int;
    }
    // If active wallet no longer exists, reset to first
    if (_activeWalletId != null &&
        !_wallets.any((w) => w['id'] == _activeWalletId)) {
      _activeWalletId = _wallets.isNotEmpty ? _wallets.first['id'] as int : null;
    }
    _loaded = true;
    notifyListeners();
  }

  void select(int? walletId) {
    _activeWalletId = walletId;
    notifyListeners();
  }

  Future<void> refreshAfterWalletChange() async {
    await load();
  }
}