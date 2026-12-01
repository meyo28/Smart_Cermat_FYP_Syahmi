import '../models/category_data.dart';
import 'gemini_service.dart';

/// Result of turning a sentence into a transaction.
class QuickEntryResult {
  final String title;
  final double amount; // always positive
  final bool isIncome;
  final String category;
  final DateTime date;
  final String? walletName;
  final String note;

  /// 'cash', 'qr', 'card' or 'transfer' if the note said how it was paid.
  final String? paymentMethod;

  /// true = Gemini understood it; false = the on-device fallback guessed.
  final bool byAi;

  const QuickEntryResult({
    required this.title,
    required this.amount,
    required this.isIncome,
    required this.category,
    required this.date,
    this.walletName,
    this.note = '',
    this.paymentMethod,
    required this.byAi,
  });
}

/// "makan nasi lemak 8 ringgit" -> transaction fields.
/// Tries Gemini first; if that fails, uses a simple keyword parser so the
/// feature still works offline or when the AI is busy.
class QuickEntry {
  static Future<QuickEntryResult?> parse(
    String text, {
    List<String> walletNames = const [],
  }) async {
    final input = text.trim();
    if (input.isEmpty) return null;

    final ai = await GeminiService().parseQuickEntry(
      input,
      expenseCategories: expenseCategories.map((c) => c.name).toList(),
      incomeCategories: incomeCategories.map((c) => c.name).toList(),
      walletNames: walletNames,
    );
    if (ai != null) {
      final title = (ai['title'] as String);
      return QuickEntryResult(
        title: title.isEmpty ? _titleFrom(input) : title,
        amount: ai['amount'] as double,
        isIncome: ai['isIncome'] as bool,
        category: ai['category'] as String,
        date: ai['date'] as DateTime,
        walletName: ai['wallet'] as String?,
        note: ai['note'] as String,
        // If the AI missed it, the keyword check still catches "guna QR".
        paymentMethod:
            (ai['paymentMethod'] as String?) ?? detectPaymentMethod(input),
        byAi: true,
      );
    }
    return parseOffline(input);
  }

  // ---------------------------------------------------------------------------
  // On-device fallback
  // ---------------------------------------------------------------------------

  static final _amountRe = RegExp(
    r'(?:rm\s*)?(\d+(?:[.,]\d{1,2})?)\s*(ringgit|hengget|rm|sen)?',
    caseSensitive: false,
  );

  static const _incomeWords = [
    'gaji', 'salary', 'elaun', 'allowance', 'ptptn', 'bonus', 'dapat',
    'terima', 'received', 'receive', 'got paid', 'refund', 'jual', 'sold',
    'freelance', 'part-time', 'part time', 'income', 'duit raya', 'hadiah',
  ];

  static const Map<String, List<String>> _expenseKeywords = {
    'Food': [
      'makan', 'minum', 'nasi', 'mee', 'mi ', 'roti', 'kopi', 'teh', 'ayam',
      'lunch', 'dinner', 'breakfast', 'sarapan', 'food', 'grabfood',
      'foodpanda', 'mamak', 'kfc', 'mcd', 'mcdonald', 'starbucks', 'tealive',
      'zus', 'bubble tea', 'snack', 'kedai makan', 'restoran', 'cafe',
    ],
    'Transport': [
      'grab', 'petrol', 'minyak', 'tol', 'toll', 'lrt', 'mrt', 'ktm', 'bas',
      'bus', 'parking', 'teksi', 'taxi', 'ride', 'maxim', 'indrive', 'tng',
    ],
    'Shopping': [
      'shopee', 'lazada', 'tiktok shop', 'baju', 'kasut', 'shopping',
      'mydin', 'aeon', 'watsons', 'guardian',
    ],
    'Bills': [
      'bil', 'bill', 'tnb', 'elektrik', 'letrik', 'unifi', 'internet', 'wifi',
      'prepaid', 'postpaid', 'topup', 'top up', 'reload', 'celcom', 'maxis',
      'digi', 'yes ', 'syabas', 'air ',
    ],
    'Housing': ['sewa', 'rent', 'rumah', 'bilik', 'hostel', 'kolej'],
    'Entertainment': [
      'wayang', 'movie', 'cinema', 'gsc', 'tgv', 'netflix', 'spotify',
      'youtube', 'game', 'steam', 'karaoke', 'concert',
    ],
    'Health': [
      'ubat', 'klinik', 'clinic', 'doctor', 'doktor', 'farmasi', 'pharmacy',
      'hospital', 'gym', 'vitamin',
    ],
    'Education': [
      'buku', 'book', 'yuran', 'fee', 'tuition', 'kursus', 'course', 'print',
      'fotostat', 'photostat', 'stationery', 'alat tulis',
    ],
    'BNPL': ['atome', 'spaylater', 'paylater', 'grab paylater', 'ansuran'],
    'Savings': ['simpan', 'save', 'tabung', 'asb', 'tabung haji'],
  };

  static const Map<String, List<String>> _incomeKeywords = {
    'Salary': ['gaji', 'salary'],
    'Bonus': ['bonus'],
    'PTPTN': ['ptptn'],
    'Freelance': ['freelance'],
    'Part-time': ['part-time', 'part time', 'parttime'],
    'Gift': ['hadiah', 'gift', 'duit raya', 'angpau', 'ang pao'],
    'Investment': ['dividen', 'dividend', 'saham', 'stock', 'asb'],
  };

  /// Filler words removed from the title.
  static const _filler = {
    'rm', 'ringgit', 'hengget', 'sen', 'untuk', 'for', 'tadi', 'harini',
    'hari', 'ini', 'today', 'semalam', 'yesterday', 'kelmarin', 'dengan',
    'pakai', 'guna', 'je', 'jer', 'dah', 'saya', 'aku', 'i', 'spent', 'spend',
    'bayar', 'paid', 'pay',
    // payment method words
    'via', 'using', 'qr', 'tng', 'tunai', 'cash', 'kad', 'card', 'debit',
    'fpx', 'duitnow', 'grabpay', 'shopeepay',
  };

  // Checked in this order, so "kad touch n go" is QR rather than card.
  static final _methodPatterns = <String, RegExp>{
    'transfer': RegExp(
        r"\b(transfer|fpx|online banking|ibg|bank in|maybank2u|m2u)\b",
        caseSensitive: false),
    'qr': RegExp(
        r"\b(qr|tng|tngo|touch ?n ?go|touch 'n go|grabpay|shopeepay|duitnow|boostpay|e-?wallet)\b",
        caseSensitive: false),
    'card': RegExp(r'\b(kad|card|debit|credit|visa|mastercard)\b',
        caseSensitive: false),
    'cash': RegExp(r'\b(cash|tunai)\b', caseSensitive: false),
  };

  /// 'cash', 'qr', 'card' or 'transfer' if [text] says how it was paid.
  static String? detectPaymentMethod(String text) {
    for (final e in _methodPatterns.entries) {
      if (e.value.hasMatch(text)) return e.key;
    }
    return null;
  }

  // --- Spoken numbers: "lima puluh sen" -> "50 sen" -------------------------

  static const _unitWords = {'ringgit', 'hengget', 'sen', 'rm'};

  static const Map<String, int> _numSmall = {
    'kosong': 0, 'zero': 0,
    'satu': 1, 'one': 1,
    'dua': 2, 'two': 2,
    'tiga': 3, 'three': 3,
    'empat': 4, 'four': 4,
    'lima': 5, 'five': 5,
    'enam': 6, 'six': 6,
    'tujuh': 7, 'seven': 7,
    'lapan': 8, 'eight': 8,
    'sembilan': 9, 'nine': 9,
    'sepuluh': 10, 'ten': 10,
    'sebelas': 11, 'eleven': 11,
    'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15,
    'sixteen': 16, 'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
    'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50,
    'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90,
  };

  static const _numScale = {
    'belas', 'puluh', 'ratus', 'seratus', 'hundred', 'ribu', 'seribu',
    'thousand',
  };

  static String _clean(String t) =>
      t.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static bool _isNumWord(String t) {
    final c = _clean(t);
    return _numSmall.containsKey(c) || _numScale.contains(c);
  }

  /// Value of a run of number words, e.g. [dua, ratus, lima, puluh] = 250.
  static int _runValue(List<String> words) {
    var total = 0; // hundreds and thousands
    var cur = 0; // the part below 100
    for (final w in words) {
      if (_numSmall.containsKey(w)) {
        cur += _numSmall[w]!;
      } else if (w == 'belas') {
        cur += 10; // dua belas = 12
      } else if (w == 'puluh') {
        cur = (cur == 0 ? 1 : cur) * 10; // lima puluh = 50
      } else if (w == 'seratus') {
        total += 100;
      } else if (w == 'ratus' || w == 'hundred') {
        total += (cur == 0 ? 1 : cur) * 100;
        cur = 0;
      } else if (w == 'seribu') {
        total += 1000;
      } else if (w == 'ribu' || w == 'thousand') {
        final base = total + cur;
        total = (base == 0 ? 1 : base) * 1000;
        cur = 0;
      }
    }
    return total + cur;
  }

  /// Turns number words into digits, but only when they sit next to a money
  /// word ("lapan ringgit", "rm lima puluh"), so "makan dengan dua kawan"
  /// keeps its "dua".
  static String _wordsToDigits(String text) {
    final tokens =
        text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final out = <String>[];
    var i = 0;
    while (i < tokens.length) {
      if (!_isNumWord(tokens[i])) {
        out.add(tokens[i]);
        i++;
        continue;
      }
      var j = i;
      while (j < tokens.length) {
        if (_isNumWord(tokens[j])) {
          j++;
          continue;
        }
        final c = _clean(tokens[j]);
        if ((c == 'dan' || c == 'and') &&
            j + 1 < tokens.length &&
            _isNumWord(tokens[j + 1])) {
          j++;
          continue;
        }
        break;
      }
      final prev = i > 0 ? _clean(tokens[i - 1]) : '';
      final next = j < tokens.length ? _clean(tokens[j]) : '';
      if (_unitWords.contains(next) || prev == 'rm') {
        final words = tokens
            .sublist(i, j)
            .map(_clean)
            .where((w) => w != 'dan' && w != 'and')
            .toList();
        out.add(_runValue(words).toString());
      } else {
        out.addAll(tokens.sublist(i, j));
      }
      i = j;
    }
    return out.join(' ');
  }

  static final _ringgitSenRe = RegExp(
    r'(\d+)\s*(?:ringgit|hengget|rm)\s*(?:dan\s*|and\s*)?(\d{1,2})\s*sen',
    caseSensitive: false,
  );

  /// "1 ringgit 50 sen" -> "1.50 ringgit".
  static String _mergeRinggitSen(String t) => t.replaceAllMapped(
        _ringgitSenRe,
        (m) {
          final v = int.parse(m[1]!) + int.parse(m[2]!) / 100;
          return '${v.toStringAsFixed(2)} ringgit';
        },
      );

  static QuickEntryResult? parseOffline(String text) =>
      _parseDigits(_mergeRinggitSen(_wordsToDigits(text)));

  static QuickEntryResult? _parseDigits(String text) {
    final lower = ' ${text.toLowerCase()} ';

    // Amount: prefer a number tagged with RM/ringgit, else the last number.
    double? amount;
    RegExpMatch? amountMatch;
    for (final m in _amountRe.allMatches(text)) {
      final raw = double.tryParse(m.group(1)!.replaceAll(',', '.'));
      if (raw == null) continue;
      final unit = m.group(2)?.toLowerCase();
      final tagged = unit != null || m.group(0)!.toLowerCase().startsWith('rm');
      final value = unit == 'sen' ? raw / 100 : raw;
      if (tagged || amount == null) {
        amount = value;
        amountMatch = m;
        if (tagged) break;
      }
    }
    if (amount == null || amount <= 0) return null;

    final isIncome = _incomeWords.any(lower.contains);
    var category = _matchCategory(
        lower, isIncome ? _incomeKeywords : _expenseKeywords);
    // "beli"/"buy" alone is vague, so it only counts if nothing better matched
    // ("beli buku" is Education, "beli barang" is Shopping).
    if (!isIncome &&
        category == 'Other' &&
        [' beli', 'buy', 'bought', 'barang'].any(lower.contains)) {
      category = 'Shopping';
    }

    final now = DateTime.now();
    var date = now;
    if (lower.contains('kelmarin')) {
      date = now.subtract(const Duration(days: 2));
    } else if (lower.contains('semalam') || lower.contains('yesterday')) {
      date = now.subtract(const Duration(days: 1));
    }

    final withoutAmount = amountMatch == null
        ? text
        : text.replaceRange(amountMatch.start, amountMatch.end, ' ');

    return QuickEntryResult(
      title: _titleFrom(withoutAmount),
      amount: amount,
      isIncome: isIncome,
      category: category,
      date: date,
      paymentMethod: detectPaymentMethod(text),
      byAi: false,
    );
  }

  static String _matchCategory(String lower, Map<String, List<String>> map) {
    for (final e in map.entries) {
      // 'grabfood' should win over 'grab', so Food is checked first.
      if (e.value.any(lower.contains)) return e.key;
    }
    return 'Other';
  }

  static String _titleFrom(String text) {
    final words = text
        .replaceAll(RegExp(r'[^\w\s\-]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .where((w) => !_filler.contains(w.toLowerCase()))
        .where((w) => double.tryParse(w) == null)
        .take(5)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase());
    final t = words.join(' ');
    return t.isEmpty ? 'Quick entry' : t;
  }
}
