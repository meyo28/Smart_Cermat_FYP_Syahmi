import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class CategoryItem {
  final String name;
  final IconData icon;
  final Color color;
  const CategoryItem(this.name, this.icon, this.color);
}

const List<CategoryItem> expenseCategories = [
  CategoryItem('Food', Icons.fastfood, Color(0xFFFF9800)),
  CategoryItem('Transport', Icons.directions_bus, Color(0xFF2196F3)),
  CategoryItem('Shopping', Icons.shopping_bag, Color(0xFF9C27B0)),
  CategoryItem('Bills', Icons.receipt_long, Color(0xFFF44336)),
  CategoryItem('Housing', Icons.home, Color(0xFF795548)),
  CategoryItem('Entertainment', Icons.movie, Color(0xFFE91E63)),
  CategoryItem('Health', Icons.local_hospital, Color(0xFF4CAF50)),
  CategoryItem('Education', Icons.school, Color(0xFF3F51B5)),
  CategoryItem('BNPL', Icons.credit_card, Color(0xFF607D8B)),
  CategoryItem('Savings', Icons.savings, Color(0xFF26A69A)),
  CategoryItem('Other', Icons.more_horiz, Color(0xFF9E9E9E)),
];

const List<CategoryItem> incomeCategories = [
  CategoryItem('Salary', Icons.work, Color(0xFF4CAF50)),
  CategoryItem('Bonus', Icons.card_giftcard, Color(0xFFFFC107)),
  CategoryItem('Investment', Icons.trending_up, Color(0xFF2196F3)),
  CategoryItem('Part-time', Icons.laptop, Color(0xFF9C27B0)),
  CategoryItem('PTPTN', Icons.account_balance, AppColors.accent),
  CategoryItem('Freelance', Icons.design_services, Color(0xFFE91E63)),
  CategoryItem('Gift', Icons.redeem, Color(0xFFFF5722)),
  CategoryItem('Other', Icons.more_horiz, Color(0xFF9E9E9E)),
];

CategoryItem getCategory(String name, {bool income = false}) {
  final list = income ? incomeCategories : expenseCategories;
  return list.firstWhere((c) => c.name == name, orElse: () => list.last);
}

// ---- Payment method (how a transaction was paid or received) ----
class PaymentMethodItem {
  final String key; // stored in the database
  final String label;
  final IconData icon;
  const PaymentMethodItem(this.key, this.label, this.icon);
}

const List<PaymentMethodItem> paymentMethods = [
  PaymentMethodItem('cash', 'Cash', Icons.payments_outlined),
  PaymentMethodItem('qr', 'QR / e-wallet', Icons.qr_code_2),
  PaymentMethodItem('card', 'Card', Icons.credit_card),
  PaymentMethodItem('transfer', 'Transfer', Icons.swap_horiz),
];

/// The method for a stored key, or null if the key is empty or unknown
/// (older transactions have no method).
PaymentMethodItem? getPaymentMethod(String? key) {
  for (final m in paymentMethods) {
    if (m.key == key) return m;
  }
  return null;
}

// ---- Wallet icon/color helpers ----
class WalletTypeItem {
  final String key;
  final String label;
  final IconData icon;
  const WalletTypeItem(this.key, this.label, this.icon);
}

const List<WalletTypeItem> walletTypes = [
  WalletTypeItem('bank', 'Bank', Icons.account_balance),
  WalletTypeItem('ewallet', 'E-Wallet', Icons.phone_android),
  WalletTypeItem('cash', 'Cash', Icons.payments),
  WalletTypeItem('credit', 'Credit Card', Icons.credit_card),
  WalletTypeItem('other', 'Other', Icons.wallet),
];

IconData walletIcon(String? type) {
  switch (type) {
    case 'bank':
      return Icons.account_balance;
    case 'ewallet':
      return Icons.phone_android;
    case 'cash':
      return Icons.payments;
    case 'credit':
      return Icons.credit_card;
    default:
      return Icons.wallet;
  }
}

const List<Color> walletColors = [
  AppColors.accent,
  Color(0xFF2196F3),
  Color(0xFFE91E63),
  Color(0xFFFF9800),
  Color(0xFF9C27B0),
  Color(0xFF4CAF50),
  Color(0xFFF44336),
  Color(0xFF607D8B),
];