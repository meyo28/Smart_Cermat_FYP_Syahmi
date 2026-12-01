import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/category_data.dart';
import '../models/wallet_state.dart';
import '../widgets/wallet_selector.dart';
import 'edit_transaction_sheet.dart';
import '../theme/app_theme.dart';

const _brand = AppColors.accent;

// =============================================================================
// Filter model
// =============================================================================

enum TxSort { newest, oldest, largest, smallest, nameAZ }

extension on TxSort {
  String get label => switch (this) {
        TxSort.newest => 'Newest',
        TxSort.oldest => 'Oldest',
        TxSort.largest => 'Largest',
        TxSort.smallest => 'Smallest',
        TxSort.nameAZ => 'Name A–Z',
      };
}

enum TxType { all, income, expense }

/// Everything the filter sheet controls. Immutable so the sheet can edit a
/// draft copy and only hand it back when the user taps "Show".
class TxFilter {
  final TxSort sort;
  final TxType type;
  final double? minAmount;
  final double? maxAmount;
  final DateTimeRange? dateRange;
  final Set<String> categories;

  /// Payment method keys (see [paymentMethods]). Empty = any, including none.
  final Set<String> methods;
  final bool scannedOnly;
  final bool receiptOnly;

  const TxFilter({
    this.sort = TxSort.newest,
    this.type = TxType.all,
    this.minAmount,
    this.maxAmount,
    this.dateRange,
    this.categories = const {},
    this.methods = const {},
    this.scannedOnly = false,
    this.receiptOnly = false,
  });

  /// Number of active filters (sort order is not counted as a filter).
  int get activeCount =>
      (type != TxType.all ? 1 : 0) +
      (minAmount != null || maxAmount != null ? 1 : 0) +
      (dateRange != null ? 1 : 0) +
      (categories.isNotEmpty ? 1 : 0) +
      (methods.isNotEmpty ? 1 : 0) +
      (scannedOnly ? 1 : 0) +
      (receiptOnly ? 1 : 0);

  TxFilter copyWith({
    TxSort? sort,
    TxType? type,
    double? Function()? minAmount,
    double? Function()? maxAmount,
    DateTimeRange? Function()? dateRange,
    Set<String>? categories,
    Set<String>? methods,
    bool? scannedOnly,
    bool? receiptOnly,
  }) =>
      TxFilter(
        sort: sort ?? this.sort,
        type: type ?? this.type,
        minAmount: minAmount != null ? minAmount() : this.minAmount,
        maxAmount: maxAmount != null ? maxAmount() : this.maxAmount,
        dateRange: dateRange != null ? dateRange() : this.dateRange,
        categories: categories ?? this.categories,
        methods: methods ?? this.methods,
        scannedOnly: scannedOnly ?? this.scannedOnly,
        receiptOnly: receiptOnly ?? this.receiptOnly,
      );

  /// Applies search text, filters and sort to [txs]. Returns a new list.
  List<Map<String, dynamic>> apply(
      List<Map<String, dynamic>> txs, String query) {
    final q = query.trim().toLowerCase();

    final out = txs.where((tx) {
      final amt = (tx['amount'] as num).toDouble();
      final abs = amt.abs();

      if (q.isNotEmpty) {
        final hay = '${tx['title'] ?? ''} ${tx['category'] ?? ''} '
                '${tx['note'] ?? ''} '
                '${getPaymentMethod(tx['paymentMethod']?.toString())?.label ?? ''}'
            .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      if (type == TxType.income && amt <= 0) return false;
      if (type == TxType.expense && amt > 0) return false;
      if (minAmount != null && abs < minAmount!) return false;
      if (maxAmount != null && abs > maxAmount!) return false;
      if (dateRange != null) {
        final d = _txDate(tx);
        if (d == null) return false;
        final day = DateTime(d.year, d.month, d.day);
        if (day.isBefore(dateRange!.start) || day.isAfter(dateRange!.end)) {
          return false;
        }
      }
      if (categories.isNotEmpty &&
          !categories.contains(tx['category']?.toString())) {
        return false;
      }
      if (methods.isNotEmpty &&
          !methods.contains(tx['paymentMethod']?.toString())) {
        return false;
      }
      if (scannedOnly && tx['isScanned'] != 1) return false;
      if (receiptOnly && !_hasReceipt(tx)) return false;
      return true;
    }).toList();

    int byDate(Map<String, dynamic> a, Map<String, dynamic> b) =>
        (a['date']?.toString() ?? '').compareTo(b['date']?.toString() ?? '');
    double absAmt(Map<String, dynamic> t) =>
        (t['amount'] as num).toDouble().abs();

    switch (sort) {
      case TxSort.newest:
        out.sort((a, b) => byDate(b, a));
      case TxSort.oldest:
        out.sort(byDate);
      case TxSort.largest:
        out.sort((a, b) => absAmt(b).compareTo(absAmt(a)));
      case TxSort.smallest:
        out.sort((a, b) => absAmt(a).compareTo(absAmt(b)));
      case TxSort.nameAZ:
        out.sort((a, b) => (a['title']?.toString() ?? '')
            .toLowerCase()
            .compareTo((b['title']?.toString() ?? '').toLowerCase()));
    }
    return out;
  }
}

DateTime? _txDate(Map<String, dynamic> tx) =>
    DateTime.tryParse(tx['date']?.toString() ?? '');

bool _hasReceipt(Map<String, dynamic> tx) =>
    (tx['receiptPath'] as String?)?.isNotEmpty ?? false;

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String _fmtDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

// =============================================================================
// Page
// =============================================================================

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});
  @override
  State<WalletPage> createState() => WalletPageState();
}

class WalletPageState extends State<WalletPage> {
  List<Map<String, dynamic>> _transactions = [];
  bool _isLoading = true;
  int? _lastWalletId;

  final _searchCtrl = TextEditingController();
  String _query = '';
  TxFilter _filter = const TxFilter();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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

  /// Re-reads the transactions (called when this tab is selected).
  Future<void> reload() => _loadData();

  Future<void> _loadData() async {
    final walletId = context.read<WalletState>().activeWalletId;
    final txs = await DatabaseHelper().getTransactions(walletId: walletId);
    if (!mounted) return;
    setState(() {
      _transactions = txs;
      _isLoading = false;
    });
  }

  Future<void> _openEditSheet(Map<String, dynamic> tx) async {
    final res = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => EditTransactionSheet(tx: tx),
    );
    if (res == true) _loadData();
  }

  Future<void> _openFilterSheet() async {
    final res = await showModalBottomSheet<TxFilter>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _FilterSheet(
        initial: _filter,
        transactions: _transactions,
        query: _query,
      ),
    );
    if (res != null) setState(() => _filter = res);
  }

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WalletState>();
    final visible = _filter.apply(_transactions, _query);
    final isFiltered = _query.trim().isNotEmpty || _filter.activeCount > 0;

    return Scaffold(
      appBar: AppBar(
        title: Text("${ws.activeWalletName} · Transactions",
            style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: WalletSelector(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
            child: Row(
              children: [
                Expanded(child: _searchBox()),
                const SizedBox(width: 10),
                _filterButton(),
              ],
            ),
          ),
          if (isFiltered && !_isLoading)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: Row(
                children: [
                  Text(
                    '${visible.length} of ${_transactions.length} transactions',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => setState(() {
                      _searchCtrl.clear();
                      _query = '';
                      _filter = TxFilter(sort: _filter.sort);
                    }),
                    child: const Text('Clear all',
                        style: TextStyle(
                            color: _brand,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadData,
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : visible.isEmpty
                      ? ListView(
                          children: [
                            const SizedBox(height: 120),
                            Center(
                              child: Text(
                                _transactions.isEmpty
                                    ? "No transactions in this wallet."
                                    : "No transactions match your search or filters.",
                                style: TextStyle(color: AppColors.textMuted),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                          itemCount: visible.length,
                          itemBuilder: (context, i) => _txRow(visible[i]),
                        ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchBox() {
    return TextField(
      controller: _searchCtrl,
      onChanged: (v) => setState(() => _query = v),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search transactions',
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() {
                  _searchCtrl.clear();
                  _query = '';
                }),
              ),
        isDense: true,
        filled: true,
        fillColor: AppColors.surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _brand),
        ),
      ),
    );
  }

  Widget _filterButton() {
    final count = _filter.activeCount;
    final active = count > 0;
    return Badge(
      isLabelVisible: active,
      label: Text('$count'),
      backgroundColor: _brand,
      offset: const Offset(-2, 2),
      child: Material(
        color: active ? _brand.withValues(alpha: 0.14) : AppColors.surfaceHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: active ? _brand : AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _openFilterSheet,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(Icons.tune,
                color: active ? _brand : AppColors.textMuted, size: 22),
          ),
        ),
      ),
    );
  }

  Widget _txRow(Map<String, dynamic> tx) {
    final double amt = (tx['amount'] as num).toDouble();
    final bool isIncome = amt > 0;
    final catItem = getCategory(tx['category'] ?? '', income: isIncome);
    final date = _txDate(tx);
    final scanned = tx['isScanned'] == 1;
    final method = getPaymentMethod(tx['paymentMethod']?.toString());

    return GestureDetector(
      onTap: () => _openEditSheet(tx),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
                color: AppColors.surfaceHigh,
                blurRadius: 4,
                offset: const Offset(0, 2))
          ],
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: catItem.color.withValues(alpha: 0.15),
              child: Icon(catItem.icon, color: catItem.color, size: 20),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(tx['title'] ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      if (scanned) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: _brand.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('AI',
                              style: TextStyle(
                                  color: _brand,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                      if (_hasReceipt(tx)) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.receipt_long,
                            size: 14, color: AppColors.textFaint),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      tx['category'] ?? '',
                      if (method != null) method.label,
                      if (date != null) _fmtDate(date),
                    ].join(' · '),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Text(
              "${isIncome ? '+' : '-'} RM ${amt.abs().toStringAsFixed(2)}",
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isIncome ? AppColors.success : AppColors.danger),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Filter sheet
// =============================================================================

class _FilterSheet extends StatefulWidget {
  final TxFilter initial;
  final List<Map<String, dynamic>> transactions;
  final String query;

  const _FilterSheet({
    required this.initial,
    required this.transactions,
    required this.query,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late TxFilter _f = widget.initial;
  late final _minCtrl = TextEditingController(text: _num(_f.minAmount));
  late final _maxCtrl = TextEditingController(text: _num(_f.maxAmount));

  static String _num(double? v) =>
      v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : '$v');

  @override
  void dispose() {
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  /// Categories to offer, based on the income/expense choice.
  List<CategoryItem> get _categoryOptions {
    switch (_f.type) {
      case TxType.income:
        return incomeCategories;
      case TxType.expense:
        return expenseCategories;
      case TxType.all:
        final seen = <String>{};
        return [...expenseCategories, ...incomeCategories]
            .where((c) => seen.add(c.name))
            .toList();
    }
  }

  void _setType(TxType t) {
    setState(() {
      // Drop selected categories that don't belong to the new type.
      final allowed = (t == TxType.income
              ? incomeCategories
              : t == TxType.expense
                  ? expenseCategories
                  : [...expenseCategories, ...incomeCategories])
          .map((c) => c.name)
          .toSet();
      _f = _f.copyWith(
        type: t,
        categories: _f.categories.where(allowed.contains).toSet(),
      );
    });
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _f.dateRange,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: _brand),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _f = _f.copyWith(dateRange: () => picked));
  }

  void _reset() {
    setState(() {
      _f = const TxFilter();
      _minCtrl.clear();
      _maxCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = _f.apply(widget.transactions, widget.query).length;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Grab handle + header
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
              child: Row(
                children: [
                  const Text('Sort & Filter',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  TextButton(
                    onPressed: _reset,
                    child: const Text('Reset',
                        style: TextStyle(color: _brand)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Scrollable content
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  _section('Sort by'),
                  _chipWrap(TxSort.values.map((s) => _choice(
                        s.label,
                        _f.sort == s,
                        () => setState(() => _f = _f.copyWith(sort: s)),
                      ))),

                  _section('Type'),
                  _chipWrap([
                    _choice('All', _f.type == TxType.all,
                        () => _setType(TxType.all)),
                    _choice('Income', _f.type == TxType.income,
                        () => _setType(TxType.income),
                        icon: Icons.arrow_downward),
                    _choice('Expense', _f.type == TxType.expense,
                        () => _setType(TxType.expense),
                        icon: Icons.arrow_upward),
                  ]),

                  _section('Amount (RM)'),
                  Row(
                    children: [
                      Expanded(child: _amountField(_minCtrl, 'Min', true)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text('–',
                            style: TextStyle(color: AppColors.textMuted)),
                      ),
                      Expanded(child: _amountField(_maxCtrl, 'Max', false)),
                    ],
                  ),

                  _section('Date'),
                  _dateTile(),

                  _section('Category'),
                  _chipWrap(_categoryOptions.map((c) {
                    final sel = _f.categories.contains(c.name);
                    return FilterChip(
                      label: Text(c.name),
                      selected: sel,
                      avatar: Icon(c.icon,
                          size: 16, color: sel ? AppColors.onAccent : c.color),
                      showCheckmark: false,
                      selectedColor: _brand,
                      labelStyle: TextStyle(
                          color: sel ? AppColors.onAccent : AppColors.text,
                          fontSize: 13),
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                      onSelected: (v) => setState(() {
                        final next = {..._f.categories};
                        v ? next.add(c.name) : next.remove(c.name);
                        _f = _f.copyWith(categories: next);
                      }),
                    );
                  })),

                  _section('Payment method'),
                  _chipWrap(paymentMethods.map((m) {
                    final sel = _f.methods.contains(m.key);
                    return FilterChip(
                      label: Text(m.label),
                      selected: sel,
                      avatar: Icon(m.icon,
                          size: 16, color: sel ? AppColors.onAccent : _brand),
                      showCheckmark: false,
                      selectedColor: _brand,
                      labelStyle: TextStyle(
                          color: sel ? AppColors.onAccent : AppColors.text,
                          fontSize: 13),
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                      onSelected: (v) => setState(() {
                        final next = {..._f.methods};
                        v ? next.add(m.key) : next.remove(m.key);
                        _f = _f.copyWith(methods: next);
                      }),
                    );
                  })),

                  _section('Receipts'),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        _switchTile(
                          value: _f.receiptOnly,
                          onChanged: (v) =>
                              setState(() => _f = _f.copyWith(receiptOnly: v)),
                          icon: Icons.receipt_long_outlined,
                          title: 'With receipt only',
                          subtitle: 'Transactions that have a receipt photo',
                        ),
                        Divider(height: 1, color: AppColors.border),
                        _switchTile(
                          value: _f.scannedOnly,
                          onChanged: (v) =>
                              setState(() => _f = _f.copyWith(scannedOnly: v)),
                          icon: Icons.document_scanner_outlined,
                          title: 'AI-scanned receipts only',
                          subtitle: 'Details were read by AI from a receipt',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Live-count button
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _brand,
                      disabledBackgroundColor: AppColors.border,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed:
                        count == 0 ? null : () => Navigator.pop(context, _f),
                    child: Text(
                      count == 0
                          ? 'No matching transactions'
                          : 'Show $count transaction${count == 1 ? '' : 's'}',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- small builders -------------------------------------------------------

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(title,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted)),
      );

  Widget _switchTile({
    required bool value,
    required ValueChanged<bool> onChanged,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return SwitchListTile(
      value: value,
      activeThumbColor: _brand,
      onChanged: onChanged,
      secondary: Icon(icon, color: _brand),
      title: Text(title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _chipWrap(Iterable<Widget> chips) =>
      Wrap(spacing: 8, runSpacing: 8, children: chips.toList());

  Widget _choice(String label, bool selected, VoidCallback onTap,
      {IconData? icon}) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      avatar: icon == null
          ? null
          : Icon(icon,
              size: 16, color: selected ? AppColors.onAccent : AppColors.textMuted),
      selectedColor: _brand,
      backgroundColor: AppColors.surfaceHigh,
      labelStyle: TextStyle(
          color: selected ? AppColors.onAccent : AppColors.text, fontSize: 13),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }

  Widget _amountField(TextEditingController ctrl, String hint, bool isMin) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (v) {
        final parsed = double.tryParse(v.trim());
        setState(() {
          _f = isMin
              ? _f.copyWith(minAmount: () => parsed)
              : _f.copyWith(maxAmount: () => parsed);
        });
      },
      decoration: InputDecoration(
        hintText: hint,
        prefixText: 'RM ',
        isDense: true,
        filled: true,
        fillColor: AppColors.surfaceHigh,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _dateTile() {
    final r = _f.dateRange;
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _pickDates,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.calendar_today_outlined,
                  size: 18, color: r == null ? AppColors.textMuted : _brand),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  r == null
                      ? 'Any date'
                      : '${_fmtDate(r.start)} – ${_fmtDate(r.end)}',
                  style: TextStyle(
                      color: r == null ? AppColors.textMuted : AppColors.text,
                      fontWeight:
                          r == null ? FontWeight.normal : FontWeight.w600),
                ),
              ),
              if (r != null)
                GestureDetector(
                  onTap: () =>
                      setState(() => _f = _f.copyWith(dateRange: () => null)),
                  child: Icon(Icons.close, size: 18, color: AppColors.textMuted),
                )
              else
                Icon(Icons.chevron_right, color: AppColors.textFaint),
            ],
          ),
        ),
      ),
    );
  }
}
