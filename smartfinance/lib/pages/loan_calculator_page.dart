import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

const Color _teal = AppColors.accent;

enum LoanType { car, home }

enum LoanMode { reducing, flat, islamic }

/// ---------------------------------------------------------------------------
/// Maths (kept separate from the UI so it is easy to unit-test and to cite in
/// the report: formulas are in the doc comments).
/// ---------------------------------------------------------------------------
class LoanResult {
  final double loan;
  final double monthly;
  final double interest;
  final double total;
  const LoanResult({
    required this.loan,
    required this.monthly,
    required this.interest,
    required this.total,
  });
}

class LoanMath {
  /// Reducing-balance (effective rate) instalment:
  /// payment = P * r / (1 - (1 + r)^-n), r = annual / 12, n = months.
  static LoanResult reducing(double principal, double annualPct, int months) {
    if (principal <= 0 || months <= 0) {
      return LoanResult(loan: principal, monthly: 0, interest: 0, total: principal);
    }
    final monthly = _reducingMonthly(principal, annualPct, months);
    final total = monthly * months;
    return LoanResult(
      loan: principal,
      monthly: monthly,
      interest: total - principal,
      total: total,
    );
  }

  /// Flat-rate: interest = P * rate * years, payment = (P + interest) / months.
  static LoanResult flat(double principal, double annualPct, int months) {
    if (principal <= 0 || months <= 0) {
      return LoanResult(loan: principal, monthly: 0, interest: 0, total: principal);
    }
    final years = months / 12.0;
    final interest = principal * (annualPct / 100) * years;
    final total = principal + interest;
    return LoanResult(
      loan: principal,
      monthly: total / months,
      interest: interest,
      total: total,
    );
  }

  /// The effective (reducing) rate that gives the same monthly payment as a
  /// flat rate. Solved by bisection because there is no closed form.
  static double effectiveRateOfFlat(double principal, double flatPct, int months) {
    if (principal <= 0 || months <= 0 || flatPct <= 0) return 0;
    final target = flat(principal, flatPct, months).monthly;
    double lo = 0, hi = 100;
    for (int i = 0; i < 60; i++) {
      final mid = (lo + hi) / 2;
      if (_reducingMonthly(principal, mid, months) < target) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  static double _reducingMonthly(double p, double annualPct, int months) {
    final r = annualPct / 100 / 12;
    if (r == 0) return p / months;
    final f = math.pow(1 + r, months).toDouble();
    return p * r * f / (f - 1);
  }
}

String _rm(double v, {int dp = 0}) {
  final s = v.toStringAsFixed(dp);
  final parts = s.split('.');
  final intPart = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );
  return 'RM $intPart${dp > 0 ? '.${parts[1]}' : ''}';
}

/// ---------------------------------------------------------------------------
/// Page
/// ---------------------------------------------------------------------------
class LoanCalculatorPage extends StatefulWidget {
  /// Optional: pass a function that sends a prompt to Gemini and returns the
  /// text. When null, the "Explain This Loan" button is hidden.
  final Future<String> Function(String prompt)? onExplain;

  const LoanCalculatorPage({super.key, this.onExplain});

  @override
  State<LoanCalculatorPage> createState() => _LoanCalculatorPageState();
}

class _LoanCalculatorPageState extends State<LoanCalculatorPage> {
  LoanType _type = LoanType.car;
  LoanMode _mode = LoanMode.reducing;

  double _price = 100000;
  double _depositPct = 10;
  double _rate = 5.5;
  double _years = 7;

  final TextEditingController _incomeCtrl = TextEditingController();
  String? _explanation;
  bool _explaining = false;

  // Slider ranges per loan type.
  double get _minPrice => _type == LoanType.car ? 10000 : 100000;
  double get _maxPrice => _type == LoanType.car ? 500000 : 3000000;
  double get _priceStep => _type == LoanType.car ? 1000 : 10000;
  double get _minYears => _type == LoanType.car ? 1 : 5;
  double get _maxYears => _type == LoanType.car ? 9 : 35;

  @override
  void dispose() {
    _incomeCtrl.dispose();
    super.dispose();
  }

  void _setType(LoanType t) {
    if (t == _type) return;
    setState(() {
      _type = t;
      _explanation = null;
      if (t == LoanType.car) {
        _price = 100000;
        _depositPct = 10;
        _rate = 5.5;
        _years = 7;
      } else {
        _price = 500000;
        _depositPct = 10;
        _rate = 4.5;
        _years = 30;
      }
    });
  }

  double get _loanAmount => _price * (1 - _depositPct / 100);
  int get _months => _years.round() * 12;

  bool get _usesFlat =>
      _mode == LoanMode.flat ||
      (_mode == LoanMode.islamic && _type == LoanType.car);

  LoanResult get _current => _usesFlat
      ? LoanMath.flat(_loanAmount, _rate, _months)
      : LoanMath.reducing(_loanAmount, _rate, _months);

  String get _modeLabel {
    switch (_mode) {
      case LoanMode.reducing:
        return 'reducing rate';
      case LoanMode.flat:
        return 'flat rate';
      case LoanMode.islamic:
        return _type == LoanType.car
            ? 'Islamic, flat profit rate'
            : 'Islamic, effective profit rate';
    }
  }

  double? get _income {
    final v = double.tryParse(_incomeCtrl.text.replaceAll(',', '').trim());
    return (v != null && v > 0) ? v : null;
  }

  @override
  Widget build(BuildContext context) {
    final res = _current;
    final reducing = LoanMath.reducing(_loanAmount, _rate, _months);
    final flat = LoanMath.flat(_loanAmount, _rate, _months);
    final effOfFlat = LoanMath.effectiveRateOfFlat(_loanAmount, _rate, _months);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Loan Calculator'),
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SegmentedButton<LoanType>(
            segments: const [
              ButtonSegment(value: LoanType.car, label: Text('Car loan')),
              ButtonSegment(value: LoanType.home, label: Text('Home loan')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => _setType(s.first),
            showSelectedIcon: false,
          ),
          const SizedBox(height: 24),

          // Headline result
          Center(
            child: Column(
              children: [
                Text('You pay every month',
                    style: TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _rm(res.monthly, dp: 2),
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w700,
                      color: _teal,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text('for ${_years.round()} years, $_modeLabel',
                    style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: res.total <= 0 ? 0 : (res.loan / res.total).clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: AppColors.warning,
              valueColor: const AlwaysStoppedAnimation(_teal),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _stat('Loan', _rm(res.loan), CrossAxisAlignment.start),
              _stat('Interest', _rm(res.interest), CrossAxisAlignment.center),
              _stat('Total', _rm(res.total), CrossAxisAlignment.end),
            ],
          ),
          const SizedBox(height: 20),

          // Inputs
          _card(
            child: Column(
              children: [
                _sliderRow(
                  label: _type == LoanType.car ? 'Car price' : 'Property price',
                  value: _rm(_price),
                  slider: Slider(
                    value: _price.clamp(_minPrice, _maxPrice),
                    min: _minPrice,
                    max: _maxPrice,
                    divisions: ((_maxPrice - _minPrice) / _priceStep).round(),
                    onChanged: (v) => setState(() {
                      _price = v;
                      _explanation = null;
                    }),
                  ),
                  minLabel: _rm(_minPrice),
                  maxLabel: _rm(_maxPrice),
                ),
                const Divider(height: 24),
                _sliderRow(
                  label: 'Deposit',
                  value:
                      '${_depositPct.round()}%  (${_rm(_price * _depositPct / 100)})',
                  slider: Slider(
                    value: _depositPct,
                    min: 0,
                    max: 50,
                    divisions: 50,
                    onChanged: (v) => setState(() {
                      _depositPct = v;
                      _explanation = null;
                    }),
                  ),
                  minLabel: '0%',
                  maxLabel: '50%',
                ),
                const Divider(height: 24),
                _sliderRow(
                  label: 'Interest rate (per year)',
                  value: '${_rate.toStringAsFixed(2)}%',
                  slider: Slider(
                    value: _rate,
                    min: 1,
                    max: 12,
                    divisions: 110,
                    onChanged: (v) => setState(() {
                      _rate = double.parse(v.toStringAsFixed(1));
                      _explanation = null;
                    }),
                  ),
                  minLabel: '1%',
                  maxLabel: '12%',
                ),
                const Divider(height: 24),
                _sliderRow(
                  label: 'Loan tenure',
                  value: '${_years.round()} years',
                  slider: Slider(
                    value: _years.clamp(_minYears, _maxYears),
                    min: _minYears,
                    max: _maxYears,
                    divisions: (_maxYears - _minYears).round(),
                    onChanged: (v) => setState(() {
                      _years = v;
                      _explanation = null;
                    }),
                  ),
                  minLabel: '${_minYears.round()}y',
                  maxLabel: '${_maxYears.round()}y',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Mode
          SegmentedButton<LoanMode>(
            segments: const [
              ButtonSegment(value: LoanMode.reducing, label: Text('Reducing')),
              ButtonSegment(value: LoanMode.flat, label: Text('Flat')),
              ButtonSegment(value: LoanMode.islamic, label: Text('Islamic')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() {
              _mode = s.first;
              _explanation = null;
            }),
            showSelectedIcon: false,
          ),
          if (_mode == LoanMode.islamic)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _type == LoanType.car
                    ? 'Islamic car financing usually quotes a flat profit rate, so this uses the flat formula. Check your bank\'s offer letter for the exact terms.'
                    : 'Islamic home financing usually quotes an effective profit rate, so this uses the reducing formula. Check your bank\'s offer letter for the exact terms.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
            ),
          const SizedBox(height: 20),

          // Flat vs reducing
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Flat vs reducing, same loan and same rate',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _compareCol('Reducing', reducing)),
                    const SizedBox(width: 12),
                    Expanded(child: _compareCol('Flat', flat)),
                  ],
                ),
                const SizedBox(height: 12),
                if (_rate > 0)
                  Text(
                    'A ${_rate.toStringAsFixed(2)}% flat rate works out to about '
                    '${effOfFlat.toStringAsFixed(1)}% on a reducing basis, and costs you '
                    '${_rm(flat.interest - reducing.interest)} more in interest.',
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Affordability
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Can you afford it?',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                TextField(
                  controller: _incomeCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Monthly income (optional)',
                    prefixText: 'RM ',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() => _explanation = null),
                ),
                if (_income != null) ...[
                  const SizedBox(height: 12),
                  _affordability(res.monthly, _income!),
                ],
              ],
            ),
          ),

          if (widget.onExplain != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _teal),
                onPressed: _explaining ? null : _explain,
                icon: _explaining
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.onAccent),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(_explaining ? 'Explaining...' : 'Explain This Loan'),
              ),
            ),
          ],
          if (_explanation != null) ...[
            const SizedBox(height: 12),
            _card(
              child: Text(_explanation!,
                  style: const TextStyle(fontSize: 14, height: 1.5)),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Estimates only. Your bank may add fees, insurance or a different rate.',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  // ---- Affordability ------------------------------------------------------
  /// Rule of thumb only: share of monthly income that goes to this instalment.
  Widget _affordability(double monthly, double income) {
    final ratio = monthly / income;
    final pct = (ratio * 100).toStringAsFixed(0);
    late final Color color;
    late final String message;
    if (ratio <= 0.30) {
      color = AppColors.success;
      message = 'Comfortable. This instalment is about $pct% of your income.';
    } else if (ratio <= 0.40) {
      color = AppColors.warning;
      message =
          'Tight. This instalment is about $pct% of your income, before your other debts and daily costs.';
    } else {
      color = AppColors.danger;
      message =
          'Risky. This instalment is about $pct% of your income, which leaves little room for other costs.';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '$message\n(Rule of thumb: 30% or less is comfortable.)',
        style: TextStyle(fontSize: 13, color: color, height: 1.4),
      ),
    );
  }

  // ---- Explain This Loan --------------------------------------------------
  String _buildPrompt() {
    final res = _current;
    final reducing = LoanMath.reducing(_loanAmount, _rate, _months);
    final flat = LoanMath.flat(_loanAmount, _rate, _months);
    final eff = LoanMath.effectiveRateOfFlat(_loanAmount, _rate, _months);
    final income = _income;
    final b = StringBuffer()
      ..writeln('Explain this Malaysian ${_type == LoanType.car ? 'car' : 'home'} loan to a young person with little finance background.')
      ..writeln('Price: ${_rm(_price)}; deposit: ${_depositPct.round()}%; loan: ${_rm(_loanAmount)}.')
      ..writeln('Rate: ${_rate.toStringAsFixed(2)}% per year; tenure: ${_years.round()} years; mode: $_modeLabel.')
      ..writeln('Monthly payment: ${_rm(res.monthly, dp: 2)}; total interest: ${_rm(res.interest)}; total paid: ${_rm(res.total)}.')
      ..writeln('Same loan as reducing rate: ${_rm(reducing.monthly, dp: 2)} per month, interest ${_rm(reducing.interest)}.')
      ..writeln('Same loan as flat rate: ${_rm(flat.monthly, dp: 2)} per month, interest ${_rm(flat.interest)}; the flat rate is roughly ${eff.toStringAsFixed(1)}% effective.');
    if (income != null) {
      b.writeln(
          'Monthly income: ${_rm(income)}; instalment is ${(res.monthly / income * 100).toStringAsFixed(0)}% of income.');
    }
    b.writeln(
        'In under 150 words: explain what the numbers mean, why flat vs reducing matters, and whether the monthly payment looks affordable (30% of income or less is a common rule of thumb). Use simple language. This is general education, not personal financial advice.');
    return b.toString();
  }

  Future<void> _explain() async {
    final fn = widget.onExplain;
    if (fn == null) return;
    setState(() {
      _explaining = true;
      _explanation = null;
    });
    try {
      final text = await fn(_buildPrompt());
      if (!mounted) return;
      setState(() => _explanation = text);
    } catch (e) {
      if (!mounted) return;
      setState(() => _explanation =
          'Could not get an explanation. Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _explaining = false);
    }
  }

  // ---- Small UI helpers ---------------------------------------------------
  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  Widget _stat(String label, String value, CrossAxisAlignment align) {
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _sliderRow({
    required String label,
    required String value,
    required Slider slider,
    required String minLabel,
    required String maxLabel,
  }) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(label)),
            const SizedBox(width: 8),
            Text(value,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 15)),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: _teal,
            thumbColor: _teal,
            inactiveTrackColor: AppColors.border,
          ),
          child: slider,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(minLabel,
                style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
            Text(maxLabel,
                style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
          ],
        ),
      ],
    );
  }

  Widget _compareCol(String title, LoanResult r) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text('${_rm(r.monthly, dp: 2)} / month',
              style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 2),
          Text('Interest ${_rm(r.interest)}',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}