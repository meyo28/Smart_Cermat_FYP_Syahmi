import 'database_helper.dart';

class HealthComponent {
  final String label;
  final int score;
  final int maxScore;
  final String detail;
  HealthComponent(this.label, this.score, this.maxScore, this.detail);
}

class HealthReport {
  final int total;
  final List<HealthComponent> components;
  final List<String> warnings;
  HealthReport(this.total, this.components, this.warnings);
}

class FinancialHealthCalculator {
  /// Financial Health Score (GLOBAL across all wallets).
  /// 1. Savings Rate (50 pts) — total income vs expense across all wallets.
  /// 2. Budget Adherence (50 pts) — every per-wallet budget evaluated
  ///    against that wallet's own spending, then scored combined.
  static Future<HealthReport> compute() async {
    final db = DatabaseHelper();
    // Global data (no wallet filter)
    final txs = await db.getTransactions();
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final monthTxs = txs.where((t) {
      final d = DateTime.parse(t['date']);
      return d.isAfter(monthStart.subtract(const Duration(seconds: 1)));
    }).toList();

    double income = 0, expense = 0;
    // Per-wallet category spend for budget checks
    final Map<int, Map<String, double>> walletCategorySpend = {};

    for (final tx in monthTxs) {
      final amt = (tx['amount'] as num).toDouble();
      final walletId = (tx['wallet_id'] as int?) ?? 0;
      if (amt > 0) {
        income += amt;
      } else {
        expense += amt.abs();
        final cat = (tx['category'] ?? 'Other') as String;
        walletCategorySpend.putIfAbsent(walletId, () => {});
        walletCategorySpend[walletId]![cat] =
            (walletCategorySpend[walletId]![cat] ?? 0) + amt.abs();
      }
    }

    // ----- 1. Savings Rate (50) -----
    int savingsScore = 0;
    String savingsDetail;
    if (income <= 0) {
      savingsScore = 0;
      savingsDetail = 'No income recorded this month.';
    } else {
      final netSavings = income - expense;
      final rate = netSavings / income;
      if (rate >= 0.20) {
        savingsScore = 50;
      } else if (rate >= 0.10) {
        savingsScore = 35;
      } else if (rate > 0) {
        savingsScore = 20;
      } else {
        savingsScore = 0;
      }
      savingsDetail = 'Savings rate: ${(rate * 100).toStringAsFixed(1)}% '
          '($savingsScore/50). Recommended target: 20%.';
    }

    // ----- 2. Budget Adherence (50) across ALL wallets -----
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final budgets = await db.getBudgets(monthKey); // walletId: null -> all
    int budgetScore = 50;
    String budgetDetail;
    int overCount = 0;
    int warningCount = 0;
    final warningList = <String>[];

    if (budgets.isEmpty) {
      budgetScore = 25;
      budgetDetail = 'No category budgets set for this month (default 25/50). '
          'Set limits to gain full control.';
    } else {
      for (final b in budgets) {
        final cat = b['category'] as String;
        final walletId = (b['wallet_id'] as int?) ?? 0;
        final limit = (b['monthlyLimit'] as num).toDouble();
        final spent = walletCategorySpend[walletId]?[cat] ?? 0;
        final ratio = limit <= 0 ? 0.0 : spent / limit;

        if (ratio >= 1.0) {
          overCount++;
          warningList.add(
              '🚨 Over Budget: $cat (RM ${spent.toStringAsFixed(2)} / RM ${limit.toStringAsFixed(2)})');
        } else if (ratio >= 0.8) {
          warningCount++;
          warningList.add(
              '⚠️ Near Limit: $cat is at ${(ratio * 100).toStringAsFixed(0)}% of limit');
        }
      }

      if (overCount == 0 && warningCount == 0) {
        budgetScore = 50;
      } else if (overCount == 0 && warningCount > 0) {
        budgetScore = 40;
      } else if (overCount == 1) {
        budgetScore = 25;
      } else if (overCount == 2) {
        budgetScore = 10;
      } else {
        budgetScore = 0;
      }

      budgetDetail =
          '$overCount budgets exceeded, $warningCount approaching limit ($budgetScore/50).';
    }

    if (income > 0 && expense > income) {
      warningList.add(
          '🚨 Overspending Alert: Expenses exceed total income by RM ${(expense - income).toStringAsFixed(2)}.');
    }

    final total = savingsScore + budgetScore;
    return HealthReport(total, [
      HealthComponent('Savings Rate', savingsScore, 50, savingsDetail),
      HealthComponent('Budget Adherence', budgetScore, 50, budgetDetail),
    ], warningList);
  }
}