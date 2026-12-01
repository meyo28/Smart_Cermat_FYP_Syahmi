import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/category_data.dart';
import '../models/wallet_state.dart';
import '../widgets/wallet_selector.dart';
import '../theme/app_theme.dart';

const _brand = AppColors.accent;
final _creditColor = AppColors.success;
final _debitColor = AppColors.danger;

const _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];
const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _dayNamesLong = [
  'Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays',
  'Fridays', 'Saturdays', 'Sundays'
];

String _rm(double v) => 'RM ${v.toStringAsFixed(2)}';

/// Short axis label: 950, 1.2k, 15k.
String _compact(double v) {
  if (v >= 1000) {
    final k = v / 1000;
    return '${k >= 10 ? k.toStringAsFixed(0) : k.toStringAsFixed(1)}k';
  }
  return v.toStringAsFixed(0);
}

// =============================================================================
// Period maths
// =============================================================================

enum ReportRange { week, month, quarter, year }

extension on ReportRange {
  String get label => switch (this) {
        ReportRange.week => 'Week',
        ReportRange.month => 'Month',
        ReportRange.quarter => 'Quarter',
        ReportRange.year => 'Year',
      };

  /// Used in "vs last week" etc.
  String get noun => label.toLowerCase();
}

/// A concrete period: [start] inclusive, [end] exclusive.
class _Period {
  final ReportRange range;
  final DateTime start;
  final DateTime end;
  const _Period(this.range, this.start, this.end);

  /// The period of [range] that contains [anchor]. Weeks start on Monday.
  factory _Period.containing(ReportRange range, DateTime anchor) {
    final y = anchor.year, m = anchor.month;
    switch (range) {
      case ReportRange.week:
        final s = DateTime(y, m, anchor.day - (anchor.weekday - 1));
        return _Period(range, s, DateTime(s.year, s.month, s.day + 7));
      case ReportRange.month:
        return _Period(range, DateTime(y, m, 1), DateTime(y, m + 1, 1));
      case ReportRange.quarter:
        final qm = ((m - 1) ~/ 3) * 3 + 1;
        return _Period(range, DateTime(y, qm, 1), DateTime(y, qm + 3, 1));
      case ReportRange.year:
        return _Period(range, DateTime(y, 1, 1), DateTime(y + 1, 1, 1));
    }
  }

  _Period shift(int delta) {
    final s = start;
    final anchor = switch (range) {
      ReportRange.week => DateTime(s.year, s.month, s.day + 7 * delta),
      ReportRange.month => DateTime(s.year, s.month + delta, 1),
      ReportRange.quarter => DateTime(s.year, s.month + 3 * delta, 1),
      ReportRange.year => DateTime(s.year + delta, 1, 1),
    };
    return _Period.containing(range, anchor);
  }

  bool get isCurrent {
    final now = DateTime.now();
    return !now.isBefore(start) && now.isBefore(end);
  }

  String get label {
    switch (range) {
      case ReportRange.week:
        final last = DateTime(end.year, end.month, end.day - 1);
        final sameMonth = start.month == last.month;
        final left = sameMonth
            ? '${start.day}'
            : '${start.day} ${_monthNames[start.month - 1]}';
        return '$left – ${last.day} ${_monthNames[last.month - 1]} ${last.year}';
      case ReportRange.month:
        return '${_monthNames[start.month - 1]} ${start.year}';
      case ReportRange.quarter:
        return 'Q${(start.month - 1) ~/ 3 + 1} ${start.year}';
      case ReportRange.year:
        return '${start.year}';
    }
  }

  /// Sub-periods for the credit vs debit chart.
  List<String> get bucketLabels {
    switch (range) {
      case ReportRange.week:
        return _dayNames;
      case ReportRange.month:
        final days = DateTime(start.year, start.month + 1, 0).day;
        final n = (days - 1) ~/ 7 + 1;
        return List.generate(n, (i) {
          final a = i * 7 + 1;
          final b = math.min(a + 6, days);
          return '$a–$b';
        });
      case ReportRange.quarter:
        return List.generate(3, (i) => _monthNames[start.month - 1 + i]);
      case ReportRange.year:
        return _monthNames;
    }
  }

  int bucketOf(DateTime d) => switch (range) {
        ReportRange.week => d.weekday - 1,
        ReportRange.month => (d.day - 1) ~/ 7,
        ReportRange.quarter => d.month - start.month,
        ReportRange.year => d.month - 1,
      };
}

// =============================================================================
// Report data
// =============================================================================

class _Report {
  double credit = 0;
  double debit = 0;
  late List<double> bucketCredit;
  late List<double> bucketDebit;
  final List<double> weekday = List.filled(7, 0);
  final Map<String, double> expenseByCat = {};
  final Map<String, double> incomeByCat = {};

  double get net => credit - debit;

  _Report(_Period p, List<Map<String, dynamic>> txs) {
    final n = p.bucketLabels.length;
    bucketCredit = List.filled(n, 0);
    bucketDebit = List.filled(n, 0);

    for (final tx in txs) {
      final amt = (tx['amount'] as num).toDouble();
      final d = DateTime.tryParse(tx['date']?.toString() ?? '');
      final cat = (tx['category'] as String?) ?? 'Other';
      final b = d == null ? -1 : p.bucketOf(d);
      final inBucket = b >= 0 && b < n;

      if (amt > 0) {
        credit += amt;
        if (inBucket) bucketCredit[b] += amt;
        incomeByCat[cat] = (incomeByCat[cat] ?? 0) + amt;
      } else if (amt < 0) {
        final abs = -amt;
        debit += abs;
        if (inBucket) bucketDebit[b] += abs;
        if (d != null) weekday[d.weekday - 1] += abs;
        expenseByCat[cat] = (expenseByCat[cat] ?? 0) + abs;
      }
    }
  }
}

// =============================================================================
// Page
// =============================================================================

class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key});
  @override
  State<InsightsPage> createState() => InsightsPageState();
}

class InsightsPageState extends State<InsightsPage> {
  bool _isLoading = true;
  _Period _period = _Period.containing(ReportRange.month, DateTime.now());
  _Report? _report;
  double? _prevDebit;
  bool _showExpenseCats = true;
  int? _lastWalletId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ws = context.watch<WalletState>();
    if (_lastWalletId != ws.activeWalletId) {
      _lastWalletId = ws.activeWalletId;
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
    }
  }

  /// Called by the shell when this tab is opened, so new transactions show.
  Future<void> reload() => _loadData();

  Future<void> _loadData() async {
    final walletId = context.read<WalletState>().activeWalletId;
    final db = DatabaseHelper();
    final p = _period;
    final prev = p.shift(-1);

    final txs = await db.getTransactionsInRange(p.start, p.end,
        walletId: walletId);
    final prevTxs = await db.getTransactionsInRange(prev.start, prev.end,
        walletId: walletId);

    if (!mounted || p != _period) return; // user moved on meanwhile
    setState(() {
      _report = _Report(p, txs);
      _prevDebit = _Report(prev, prevTxs).debit;
      _isLoading = false;
    });
  }

  void _setRange(ReportRange r) {
    if (r == _period.range) return;
    setState(() => _period = _Period.containing(r, DateTime.now()));
    _loadData();
  }

  void _shift(int delta) {
    setState(() => _period = _period.shift(delta));
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WalletState>();
    final r = _report;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: WalletSelector(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _rangeTabs(),
          ),
          _periodNavigator(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadData,
              child: _isLoading || r == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: r.credit == 0 && r.debit == 0
                          ? [
                              const SizedBox(height: 100),
                              Center(
                                child: Text(
                                  'No transactions in ${_period.label}\nfor ${ws.activeWalletName}.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: AppColors.textMuted),
                                ),
                              ),
                            ]
                          : [
                              _summaryCard(r),
                              const SizedBox(height: 16),
                              _creditDebitCard(r),
                              const SizedBox(height: 16),
                              _weekdayCard(r),
                              const SizedBox(height: 16),
                              _categoryCard(r),
                            ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Header controls
  // ---------------------------------------------------------------------------

  Widget _rangeTabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: ReportRange.values.map((range) {
          final sel = range == _period.range;
          return Expanded(
            child: GestureDetector(
              onTap: () => _setRange(range),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: sel ? AppColors.surfaceTop : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: sel
                      ? [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 2))
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  range.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                    color: sel ? _brand : AppColors.textMuted,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _periodNavigator() {
    final canGoNext = !_period.isCurrent &&
        _period.shift(1).start.isBefore(DateTime.now());
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
              onPressed: () => _shift(-1),
              icon: const Icon(Icons.chevron_left)),
          Expanded(
            child: Column(
              children: [
                Text(_period.label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15)),
                if (!_period.isCurrent)
                  GestureDetector(
                    onTap: () {
                      setState(() => _period =
                          _Period.containing(_period.range, DateTime.now()));
                      _loadData();
                    },
                    child: Text('Back to this ${_period.range.noun}',
                        style: const TextStyle(
                            color: _brand,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
          IconButton(
              onPressed: canGoNext ? () => _shift(1) : null,
              icon: const Icon(Icons.chevron_right)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Cards
  // ---------------------------------------------------------------------------

  Widget _card({required String title, String? subtitle, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: AppColors.border,
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  /// Net figure + credit/debit totals + change in spending vs last period.
  Widget _summaryCard(_Report r) {
    final net = r.net;
    final prev = _prevDebit ?? 0;
    String? change;
    bool spentMore = false;
    if (prev > 0) {
      final pct = (r.debit - prev) / prev * 100;
      spentMore = pct > 0;
      change =
          '${pct.abs().toStringAsFixed(0)}% ${spentMore ? 'more' : 'less'} spending than last ${_period.range.noun}';
    } else if (r.debit > 0) {
      change = 'No spending recorded last ${_period.range.noun}';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0C6B73), Color(0xFF0A2540)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
        boxShadow: AppColors.glow(AppColors.accent, 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Net cash flow',
              style: TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            '${net >= 0 ? '+' : '-'} ${_rm(net.abs())}',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                  child: _summaryStat(
                      'Credit (in)', r.credit, Icons.arrow_downward)),
              Container(width: 1, height: 34, color: Colors.white24),
              const SizedBox(width: 14),
              Expanded(
                  child:
                      _summaryStat('Debit (out)', r.debit, Icons.arrow_upward)),
            ],
          ),
          if (change != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                      prev > 0
                          ? (spentMore
                              ? Icons.trending_up
                              : Icons.trending_down)
                          : Icons.info_outline,
                      color: Colors.white,
                      size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(change,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryStat(String label, double value, IconData icon) {
    return Row(
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: Colors.white.withValues(alpha: 0.18),
          child: Icon(icon, color: Colors.white, size: 15),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(_rm(value),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _creditDebitCard(_Report r) {
    final labels = _period.bucketLabels;
    final maxV = [...r.bucketCredit, ...r.bucketDebit].fold<double>(0, math.max);
    final many = labels.length > 7;
    final rodW = many ? 7.0 : 12.0;

    final subtitle = switch (_period.range) {
      ReportRange.week => 'Money in and out each day',
      ReportRange.month => 'Money in and out each week of the month',
      _ => 'Money in and out each month',
    };

    return _card(
      title: 'Credit vs Debit',
      subtitle: subtitle,
      child: Column(
        children: [
          SizedBox(
            height: 190,
            child: BarChart(
              BarChartData(
                maxY: _niceMax(maxV),
                alignment: BarChartAlignment.spaceAround,
                barGroups: List.generate(labels.length, (i) {
                  return BarChartGroupData(
                    x: i,
                    barsSpace: 3,
                    barRods: [
                      BarChartRodData(
                        toY: r.bucketCredit[i],
                        color: _creditColor,
                        width: rodW,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      BarChartRodData(
                        toY: r.bucketDebit[i],
                        color: _debitColor,
                        width: rodW,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ],
                  );
                }),
                titlesData: _titles(labels, _niceMax(maxV),
                    bottomFont: many ? 9 : 11),
                gridData: _grid(_niceMax(maxV)),
                borderData: FlBorderData(show: false),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.surfaceTop,
                    getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                      '${labels[group.x]}\n${ri == 0 ? 'In' : 'Out'}: ${_rm(rod.toY)}',
                      const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _legendDot(_creditColor, 'Credit (in)'),
              const SizedBox(width: 18),
              _legendDot(_debitColor, 'Debit (out)'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _weekdayCard(_Report r) {
    final total = r.weekday.fold<double>(0, (a, b) => a + b);
    final maxV = r.weekday.fold<double>(0, math.max);
    final top = total == 0 ? -1 : r.weekday.indexOf(maxV);

    return _card(
      title: 'Spending by day of week',
      subtitle: top < 0
          ? 'No spending in this period'
          : 'You spend most on ${_dayNamesLong[top]}: ${_rm(maxV)} '
              '(${(maxV / total * 100).toStringAsFixed(0)}% of spending)',
      child: SizedBox(
        height: 170,
        child: BarChart(
          BarChartData(
            maxY: _niceMax(maxV),
            alignment: BarChartAlignment.spaceAround,
            barGroups: List.generate(7, (i) {
              return BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: r.weekday[i],
                  width: 18,
                  color: i == top ? _brand : _brand.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(5),
                ),
              ]);
            }),
            titlesData: _titles(_dayNames, _niceMax(maxV)),
            gridData: _grid(_niceMax(maxV)),
            borderData: FlBorderData(show: false),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => AppColors.surfaceTop,
                getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                  '${_dayNames[group.x]}: ${_rm(rod.toY)}',
                  const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryCard(_Report r) {
    final isExp = _showExpenseCats;
    final data = isExp ? r.expenseByCat : r.incomeByCat;
    final total = isExp ? r.debit : r.credit;
    final entries = data.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return _card(
      title: 'By category',
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Debit')),
                ButtonSegment(value: false, label: Text('Credit')),
              ],
              selected: {_showExpenseCats},
              showSelectedIcon: false,
              onSelectionChanged: (s) =>
                  setState(() => _showExpenseCats = s.first),
            ),
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                  'No ${isExp ? 'debit' : 'credit'} transactions in this period.',
                  style: TextStyle(color: AppColors.textMuted)),
            )
          else ...[
            SizedBox(
              height: 180,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 55,
                      sections: entries.map((e) {
                        final c = getCategory(e.key, income: !isExp);
                        return PieChartSectionData(
                          value: e.value,
                          color: c.color,
                          radius: 26,
                          showTitle: false,
                        );
                      }).toList(),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(isExp ? 'Total out' : 'Total in',
                          style:
                              TextStyle(color: AppColors.textMuted, fontSize: 11)),
                      Text(_rm(total),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ...entries.map((e) {
              final c = getCategory(e.key, income: !isExp);
              final pct = total == 0 ? 0.0 : e.value / total;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: c.color.withValues(alpha: 0.15),
                      child: Icon(c.icon, color: c.color, size: 16),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(e.key,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13)),
                              ),
                              Text(_rm(e.value),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13)),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: pct,
                                    minHeight: 6,
                                    color: c.color,
                                    backgroundColor: AppColors.surfaceHigh,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 34,
                                child: Text(
                                    '${(pct * 100).toStringAsFixed(0)}%',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Chart helpers
  // ---------------------------------------------------------------------------

  /// Rounds the axis top up to a tidy number so grid lines land on round values.
  double _niceMax(double v) {
    if (v <= 0) return 4; // empty chart: axis 0,1,2,3,4
    final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final step in [1, 2, 2.5, 5, 10]) {
      if (v <= step * mag) return step * mag;
    }
    return 10 * mag;
  }

  FlTitlesData _titles(List<String> labels, double maxY,
      {double bottomFont = 11}) {
    return FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 34,
          interval: maxY / 4,
          getTitlesWidget: (v, meta) => Text(_compact(v),
              style: TextStyle(color: AppColors.textFaint, fontSize: 10)),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 24,
          getTitlesWidget: (v, meta) {
            final i = v.toInt();
            if (i < 0 || i >= labels.length) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(labels[i],
                  style:
                      TextStyle(color: AppColors.textMuted, fontSize: bottomFont)),
            );
          },
        ),
      ),
    );
  }

  FlGridData _grid(double maxY) => FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: maxY / 4,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: AppColors.border, strokeWidth: 1),
      );

  Widget _legendDot(Color c, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      );
}
