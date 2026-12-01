import 'loan.dart';

/// What the SmartCermat server sends the app, parsed defensively: anything
/// missing or the wrong type falls back to a safe default, so a damaged or
/// outdated response can never break the app.

int? _asInt(Object? v) => v is num && v == v.toInt() ? v.toInt() : null;
String _asString(Object? v, [String fallback = '']) => v is String ? v : fallback;

enum AnnouncementLevel { info, warning, success }

class Announcement {
  final int id;
  final String title;
  final String message;
  final AnnouncementLevel level;

  const Announcement({
    required this.id,
    required this.title,
    required this.message,
    this.level = AnnouncementLevel.info,
  });

  static Announcement? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = _asInt(json['id']);
    final title = _asString(json['title']).trim();
    final message = _asString(json['message']).trim();
    if (id == null || title.isEmpty || message.isEmpty) return null;
    final level = AnnouncementLevel.values.firstWhere(
      (l) => l.name == json['level'],
      orElse: () => AnnouncementLevel.info,
    );
    return Announcement(id: id, title: title, message: message, level: level);
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'message': message, 'level': level.name};
}

class Article {
  final int id;
  final String title;
  final String summary;
  final String body;
  final String category;
  final String language; // 'en' or 'ms'
  final int sortOrder;

  const Article({
    required this.id,
    required this.title,
    this.summary = '',
    required this.body,
    this.category = 'Money Basics',
    this.language = 'en',
    this.sortOrder = 100,
  });

  /// About how long it takes to read (200 words a minute, at least 1).
  int get readMinutes {
    final words = body.trim().isEmpty ? 0 : body.trim().split(RegExp(r'\s+')).length;
    return (words / 200).ceil().clamp(1, 60);
  }

  static Article? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = _asInt(json['id']);
    final title = _asString(json['title']).trim();
    final body = _asString(json['body']);
    if (id == null || title.isEmpty || body.trim().isEmpty) return null;
    return Article(
      id: id,
      title: title,
      summary: _asString(json['summary']).trim(),
      body: body,
      category: _asString(json['category'], 'Money Basics'),
      language: _asString(json['language'], 'en') == 'ms' ? 'ms' : 'en',
      sortOrder: _asInt(json['sort_order']) ?? 100,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'summary': summary,
        'body': body,
        'category': category,
        'language': language,
        'sort_order': sortOrder,
      };
}

/// Settings the admin controls from the dashboard.
class RemoteConfig {
  /// True once a real response from the server has been seen.
  final bool fetched;
  final bool aiEnabled;
  final String aiReason; // ok, switched_off, no_key
  final List<String> aiModels;
  final LoanThresholds? thresholds;
  final List<LoanProvider>? providers;
  final List<Announcement> announcements;

  const RemoteConfig({
    this.fetched = false,
    this.aiEnabled = true,
    this.aiReason = 'ok',
    this.aiModels = const [],
    this.thresholds,
    this.providers,
    this.announcements = const [],
  });

  static const defaults = RemoteConfig();

  factory RemoteConfig.fromJson(Map<String, dynamic> json) {
    final models = json['ai_models'];
    final anns = json['announcements'];
    return RemoteConfig(
      fetched: true,
      aiEnabled: json['ai_enabled'] is bool ? json['ai_enabled'] as bool : true,
      aiReason: _asString(json['ai_reason'], 'ok'),
      aiModels: models is List
          ? models.whereType<String>().where((m) => m.trim().isNotEmpty).toList()
          : const [],
      thresholds: LoanThresholds.tryParse(json['loan_thresholds']),
      providers: LoanRules.tryParseProviders(json['loan_providers']),
      announcements: anns is List
          ? anns.map(Announcement.tryParse).whereType<Announcement>().take(3).toList()
          : const [],
    );
  }

  /// For saving the last response on the phone, so it still works offline.
  Map<String, dynamic> toJson() => {
        'ai_enabled': aiEnabled,
        'ai_reason': aiReason,
        'ai_models': aiModels,
        if (thresholds != null) 'loan_thresholds': thresholds!.toJson(),
        if (providers != null)
          'loan_providers': [
            for (final p in providers!)
              {'name': p.name, 'bnpl': p.bnpl, 'installments': p.defaultInstallments}
          ],
        'announcements': [for (final a in announcements) a.toJson()],
      };
}
