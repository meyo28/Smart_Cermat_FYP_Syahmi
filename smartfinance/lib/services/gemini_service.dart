import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'cloud.dart';
import 'offline_coach.dart';

/// Why the last AI request did not work, so the screen can say something useful.
enum AiFailure { none, switchedOff, notConfigured, rateLimited, dailyLimit, unavailable }

class GeminiService {
  /// Normally a key built into the app (--dart-define=GEMINI_API_KEY=...) is
  /// used. When a SmartCermat server is set up (see Cloud), requests go through
  /// it instead and the key stays on the server.
  GeminiService({http.Client? client, Cloud? cloud, String? apiKey})
      : _client = client ?? http.Client(),
        _cloud = cloud ?? Cloud.instance,
        _apiKey = apiKey ?? GeminiService.apiKey;

  static const String apiKey = String.fromEnvironment('GEMINI_API_KEY');

  final http.Client _client;
  final Cloud _cloud;
  final String _apiKey;

  /// What went wrong with the most recent request (none if it worked).
  static AiFailure lastFailure = AiFailure.none;

  /// Tried in order. If one is overloaded, times out, or doesn't exist for
  /// your key (404), the next one is used.
  static const List<String> models = [
    'gemini-3.5-flash-lite',
    'gemini-3.6-flash', // fallback if the first is unavailable
  ];

  static const int _maxAttemptsPerModel = 2;
  static const Duration _requestTimeout = Duration(seconds: 45);

  static const List<String> _categories = [
    'Food',
    'Transport',
    'Shopping',
    'Bills',
    'Housing',
    'Entertainment',
    'Health',
    'Education',
  ];

  bool get _useProxy => _cloud.enabled;

  bool get isConfigured => _useProxy || _apiKey.isNotEmpty;

  /// The server decides which models may be used when it is in charge.
  List<String> get _models => _useProxy && _cloud.config.aiModels.isNotEmpty
      ? _cloud.config.aiModels
      : models;

  // ---------------------------------------------------------------------------
  // Shared request helper: retry on overload, switch model on timeout / 404
  // ---------------------------------------------------------------------------
  /// [task] tells the server which feature asked (for its usage numbers only).
  Future<http.Response?> _generate(String body, {String task = 'other'}) async {
    lastFailure = AiFailure.none;
    if (_cloud.aiBlocked) {
      lastFailure = AiFailure.switchedOff;
      return null;
    }

    final proxyHeaders = _useProxy
        ? {'Content-Type': 'application/json', ...await _cloud.headers(install: true, task: task)}
        : null;

    for (final m in _models) {
      final uri = _useProxy
          ? _cloud.uri('gemini.php', {'model': m})
          : Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent');

      for (var attempt = 0; attempt < _maxAttemptsPerModel; attempt++) {
        try {
          final res = await _client
              .post(
                uri,
                headers: proxyHeaders ??
                    {
                      'Content-Type': 'application/json',
                      'x-goog-api-key': _apiKey,
                    },
                body: body,
              )
              .timeout(_requestTimeout);

          if (res.statusCode == 200) return res;

          debugPrint('AI [$m] attempt ${attempt + 1}: ${res.statusCode}');

          // The SmartCermat server refusing on purpose (its own message, not
          // Google's): do not retry, and remember why.
          if (_useProxy) {
            final why = _serverRefusal(res);
            if (why != null) {
              lastFailure = why;
              return null;
            }
          }

          // Model missing or retired: go straight to the next model
          if (res.statusCode == 404) break;

          // Temporary overload: short wait, then retry this model
          if (res.statusCode == 503 ||
              res.statusCode == 429 ||
              res.statusCode == 500) {
            if (attempt < _maxAttemptsPerModel - 1) {
              await Future.delayed(Duration(seconds: 1 << attempt));
            }
            continue;
          }

          // 400 / 401 / 403: a problem with the request or key, so stop
          debugPrint('AI Error [$m] ${res.statusCode}');
          lastFailure = AiFailure.unavailable;
          return null;
        } on TimeoutException {
          // A hanging model rarely recovers within seconds, so switch models
          debugPrint('AI [$m] timeout, switching model');
          break;
        } catch (e) {
          debugPrint('AI network error [$m]: $e');
          if (attempt < _maxAttemptsPerModel - 1) {
            await Future.delayed(Duration(seconds: 1 << attempt));
          }
        }
      }
    }
    lastFailure = AiFailure.unavailable;
    return null;
  }

  /// Recognises the server's own refusals, which look like {"error": "rate_limited"}
  /// (a string). Google's errors have an object there, so they are not mistaken for these.
  AiFailure? _serverRefusal(http.Response res) {
    try {
      final j = jsonDecode(res.body);
      if (j is! Map || j['error'] is! String) return null;
      switch (j['error']) {
        case 'ai_disabled':
          return AiFailure.switchedOff;
        case 'ai_not_configured':
          return AiFailure.notConfigured;
        case 'rate_limited':
          return AiFailure.rateLimited;
        case 'daily_limit':
          return AiFailure.dailyLimit;
        case 'unauthorized':
        case 'bad_install_id':
        case 'model_not_allowed':
          return AiFailure.unavailable;
      }
    } catch (_) {}
    return null;
  }

  /// Pulls the JSON object out of Gemini's response text.
  Map<String, dynamic>? _parseJsonResponse(http.Response res) {
    try {
      final text = jsonDecode(res.body)['candidates'][0]['content']['parts'][0]
          ['text'] as String;
      final cleaned =
          text.replaceAll('```json', '').replaceAll('```', '').trim();
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (e) {
      debugPrint('AI parse error: $e');
      return null;
    }
  }

  /// Pulls the plain reply text out of Gemini's response.
  /// Joins all text parts, since longer replies can be split across several.
  String? _parseTextResponse(http.Response res) {
    try {
      final candidates = jsonDecode(res.body)['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) {
        // Usually means the prompt was blocked by safety filters.
        debugPrint('AI returned no candidates: ${res.body}');
        return null;
      }
      final parts = candidates[0]['content']?['parts'] as List? ?? [];
      final text = parts
          .map((p) => p['text'])
          .whereType<String>()
          .join()
          .trim();
      return text.isEmpty ? null : text;
    } catch (e) {
      debugPrint('AI text parse error: $e');
      return null;
    }
  }

  String _mimeTypeFor(File file) {
    final path = file.path.toLowerCase();
    if (path.endsWith('.png')) return 'image/png';
    if (path.endsWith('.webp')) return 'image/webp';
    if (path.endsWith('.heic')) return 'image/heic';
    if (path.endsWith('.heif')) return 'image/heif';
    return 'image/jpeg';
  }

  // ---------------------------------------------------------------------------
  // Plain text generation
  // ---------------------------------------------------------------------------
  /// Sends [prompt] and returns Gemini's reply as plain text, or null if the
  /// request failed, was blocked, or the key is not set.
  ///
  /// [systemInstruction] sets the assistant's role/persona separately from
  /// the prompt. [temperature] (0.0 to 2.0) controls how creative the reply is.
  Future<String?> generateText(
    String prompt, {
    String? systemInstruction,
    double? temperature,
  }) async {
    if (!isConfigured) {
      debugPrint('AI Error: GEMINI_API_KEY is not set');
      return null;
    }

    final body = jsonEncode({
      if (systemInstruction != null)
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction}
          ]
        },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt}
          ]
        }
      ],
      if (temperature != null)
        'generationConfig': {'temperature': temperature},
    });

    final res = await _generate(body, task: 'other');
    if (res == null) return null;
    return _parseTextResponse(res);
  }

  // ---------------------------------------------------------------------------
  // Speak or Type: sentence -> transaction fields
  // ---------------------------------------------------------------------------
  /// Turns a casual sentence (BM, English or mixed) like
  /// "makan nasi lemak 8 ringgit" into transaction fields:
  /// { title, amount (positive), isIncome, category, date (DateTime),
  ///   wallet (one of [walletNames] or null), note }
  /// Returns null if the request failed or no amount could be found.
  Future<Map<String, dynamic>?> parseQuickEntry(
    String text, {
    required List<String> expenseCategories,
    required List<String> incomeCategories,
    List<String> walletNames = const [],
  }) async {
    if (!isConfigured) return null;

    final now = DateTime.now();
    const days = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday',
      'Friday', 'Saturday', 'Sunday'
    ];
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final prompt = '''
You turn a Malaysian user's quick note into ONE money transaction. The note may be in Bahasa Malaysia, English, Manglish or mixed, and may come from speech recognition (so expect small spelling mistakes, and numbers written as words, e.g. "lapan ringgit" = 8, "lima puluh sen" = 0.50, "seratus" = 100).

Today is ${days[now.weekday - 1]}, $today.

Note: "$text"

Rules:
- "type": "income" if money came IN (gaji, salary, elaun, allowance, PTPTN, bonus, dapat duit, terima, refund, jual/sold, freelance pay). Otherwise "expense".
- "amount": positive number in RM. "RM", "ringgit", "hengget", "rm" all mean MYR. null if there is no amount.
- "category": expense must be exactly one of: ${expenseCategories.join(', ')}. Income must be exactly one of: ${incomeCategories.join(', ')}. Use "Other" if unsure.
- "title": short, tidy name of what it was, in the user's language, Title Case, no amount (e.g. "Nasi Lemak", "Grab to UiTM", "Gaji Part-time").
- "date": YYYY-MM-DD. Work out relative words: semalam/yesterday, kelmarin/day before yesterday, "Isnin lepas"/"last Monday". Default to today.
- "wallet": ${walletNames.isEmpty ? 'always null.' : 'if the note says how they paid and it matches one of these wallet names, return that exact name, else null: ${walletNames.join(', ')}.'}
- "note": any extra detail worth keeping (e.g. who with, where), or "".
- "paymentMethod": how it was paid or received, only if the note says so. One of: "cash" (cash, tunai), "qr" (QR, Touch 'n Go / TNG, GrabPay, ShopeePay, DuitNow, e-wallet), "card" (kad, debit, credit card), "transfer" (bank transfer, FPX, online banking, IBG). null if not mentioned.

Reply with ONLY JSON:
{"title": "...", "amount": 8.0, "type": "expense", "category": "Food", "date": "$today", "wallet": null, "note": "", "paymentMethod": null}
''';

    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt}
          ]
        }
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'temperature': 0.1,
      },
    });

    final res = await _generate(body, task: 'quick_entry');
    if (res == null) return null;
    final data = _parseJsonResponse(res);
    if (data == null) return null;

    try {
      final amount = (data['amount'] as num?)?.toDouble().abs();
      if (amount == null || amount == 0) return null;

      final isIncome = data['type']?.toString() == 'income';
      final allowed = isIncome ? incomeCategories : expenseCategories;
      final cat = data['category']?.toString() ?? 'Other';

      // Keep today's time of day so ordering within a day still works.
      final parsedDay = DateTime.tryParse(data['date']?.toString() ?? '');
      final date = parsedDay == null
          ? now
          : DateTime(parsedDay.year, parsedDay.month, parsedDay.day,
              now.hour, now.minute, now.second);

      final wallet = data['wallet']?.toString();
      final method = data['paymentMethod']?.toString().toLowerCase();
      return {
        'paymentMethod': const {'cash', 'qr', 'card', 'transfer'}.contains(method)
            ? method
            : null,
        'title': (data['title'] ?? '').toString().trim(),
        'amount': amount,
        'isIncome': isIncome,
        'category': allowed.contains(cat) ? cat : 'Other',
        'date': date.isAfter(now) ? now : date,
        'wallet': walletNames.contains(wallet) ? wallet : null,
        'note': (data['note'] ?? '').toString().trim(),
      };
    } catch (e) {
      debugPrint('AI quick entry field error: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Receipt scanning
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>?> scanReceipt(File imageFile) async {
    if (!isConfigured) {
      debugPrint('AI Error: GEMINI_API_KEY is not set');
      return null;
    }

    const prompt = '''
You are a receipt scanner. Extract the merchant name, total amount, and category from this receipt.
The category must be exactly one of: Food, Transport, Shopping, Bills, Housing, Entertainment, Health, Education.
Respond with JSON in this format:
{"title": "Merchant Name", "amount": 24.50, "category": "Food"}
''';

    final bytes = await imageFile.readAsBytes();

    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inline_data': {
                'mime_type': _mimeTypeFor(imageFile),
                'data': base64Encode(bytes),
              }
            },
          ]
        }
      ],
      'generationConfig': {'responseMimeType': 'application/json'},
    });

    final res = await _generate(body, task: 'scan_receipt');
    if (res == null) return null;

    final data = _parseJsonResponse(res);
    if (data == null) return null;

    try {
      final category = data['category']?.toString() ?? 'Shopping';
      return {
        'title': data['title'].toString(),
        'amount': (data['amount'] as num).toDouble(),
        'category': _categories.contains(category) ? category : 'Shopping',
      };
    } catch (e) {
      debugPrint('AI receipt field error: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Chat with transaction data
  // ---------------------------------------------------------------------------
  /// Returns a structured response:
  /// { "answer": "...", "dataUsed": ["Food: RM 320", ...], "limitations": "..." }
  ///
  /// [loanSummary] is the user's Loans & BNPL plans as plain text (see
  /// `loansForAi`); pass '' or null when they have none.
  Future<Map<String, dynamic>?> chatWithData(
      String userQuery, List<Map<String, dynamic>> transactions,
      {String? loanSummary}) async {
    if (!isConfigured) return null;

    // Decided here, not left to the model: a short English question used to get a
    // Bahasa Malaysia answer because the assistant is described as Malaysian.
    final replyLanguage =
        OfflineCoach.looksMalay(userQuery) ? 'Bahasa Malaysia' : 'English';
    final hasLoans = loanSummary != null && loanSummary.trim().isNotEmpty;
    final loanSection = hasLoans
        ? '''

The user's loan and BNPL plans (from the Loans tracker; paid in equal monthly instalments):
$loanSummary

When the question is about debt, BNPL, instalments, affordability or borrowing, use these plans. Be kind and practical, never judgemental. Gently point out risks that are really in the data (overdue payments, instalments taking a large share of income, many BNPL plans at once) and suggest one concrete next step. As a general guideline, instalments under about 30% of income are easier to manage. Do not invent plans or figures that are not listed.
'''
        : '';

    final txData = transactions.map((tx) {
      final date = tx['date'].toString().split('T')[0];
      return 'Date: $date, Title: ${tx['title']}, Category: ${tx['category']}, '
          'Amount: RM ${tx['amount']}';
    }).join('\n');

    final prompt = '''
You are SmartCermat, a Malaysian personal financial assistant. Reply in the same language the user used (Bahasa Malaysia, English, or mixed).

Here is the user's recent transaction data (SQLite, on-device):
${txData.isEmpty ? 'No transactions recorded yet.' : txData}
$loanSection
The user asks: "$userQuery"

LANGUAGE RULE: the question above is in $replyLanguage, so write every field of your reply ("answer", "dataUsed" and "limitations") in $replyLanguage. Do not use any other language, even if the data or these instructions are in a different one.

Reply with ONLY a JSON object in this exact shape:
{
  "answer": "short, conversational reply under 60 words",
  "dataUsed": ["specific facts you used, e.g. 'Food total: RM 320'"],
  "limitations": "one sentence about what the data does not include"
}

You understand PTPTN, e-wallets, BNPL, and EPF. This is educational guidance, not licensed financial advice.
''';

    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt}
          ]
        }
      ],
      'generationConfig': {'responseMimeType': 'application/json'},
    });

    final res = await _generate(body, task: 'chat');
    if (res == null) return null;

    final data = _parseJsonResponse(res);
    if (data == null) return null;

    return {
      'answer': (data['answer'] ?? '').toString(),
      'dataUsed': List<String>.from(data['dataUsed'] ?? []),
      'limitations': (data['limitations'] ?? '').toString(),
    };
  }
}