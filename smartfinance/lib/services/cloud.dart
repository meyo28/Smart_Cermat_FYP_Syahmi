import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/loan.dart';
import '../models/remote_models.dart';

/// The version sent along with feedback.
const String appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

/// How a feedback message went.
enum FeedbackResult { sent, notConfigured, tooShort, rateLimited, rejected, offline }

/// Talks to the SmartCermat admin server: learning articles, announcements,
/// loan settings, the AI proxy and feedback.
///
/// The app works fully without it. Build with
///   --dart-define=API_BASE=http://10.0.2.2/FYP1/admin/api --dart-define=APP_TOKEN=...
/// to turn it on. Everything it downloads is cached on the phone, so the app
/// keeps working offline.
class Cloud extends ChangeNotifier {
  Cloud({String? baseUrl, String? token, http.Client? client})
      : defaultBaseUrl = _trimSlash(baseUrl ?? const String.fromEnvironment('API_BASE')),
        baseUrl = _trimSlash(baseUrl ?? const String.fromEnvironment('API_BASE')),
        token = token ?? const String.fromEnvironment('APP_TOKEN'),
        _client = client ?? http.Client();

  /// The one used by the app. Tests swap it for their own.
  static Cloud instance = Cloud();

  /// The address the app was built with.
  final String defaultBaseUrl;

  /// The address in use now: the one typed in the app if there is one,
  /// otherwise the one the app was built with.
  String baseUrl;
  final String token;
  final http.Client _client;

  /// Does this build have a server token? Without one the server stays off,
  /// so the address screen is hidden too.
  bool get hasToken => token.isNotEmpty;

  /// Has the address been changed from the built-in one?
  bool get usingCustomUrl => baseUrl != defaultBaseUrl;

  RemoteConfig config = RemoteConfig.defaults;
  List<Article> articles = const [];
  DateTime? lastRefresh;

  static const _kConfig = 'cloud_config';
  static const _kArticles = 'cloud_articles';
  static const _kInstall = 'cloud_install_id';
  static const _kBaseUrl = 'cloud_base_url';
  static const _kDismissed = 'cloud_dismissed_announcements';
  static const _timeout = Duration(seconds: 8);

  static String _trimSlash(String s) => s.endsWith('/') ? s.substring(0, s.length - 1) : s;

  /// Is a server set up in this build?
  bool get enabled => baseUrl.isNotEmpty && token.isNotEmpty;

  /// The server says the AI is switched off (or has no key).
  bool get aiBlocked => enabled && config.fetched && !config.aiEnabled;

  Uri uri(String endpoint, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl/$endpoint').replace(queryParameters: query);

  /// Headers every request carries. The install id is added when asked for.
  Future<Map<String, String>> headers({bool install = false, String? task}) async => {
        'X-App-Token': token,
        if (install) 'X-Install-Id': await installId(),
        'X-Task': ?task,
      };

  // ---- install id ------------------------------------------------------------

  String? _installId;

  /// A random code made once per install. It is not tied to an account or a
  /// person; the server only uses it to limit requests and to tell feedback
  /// from different phones apart.
  Future<String> installId() async {
    if (_installId != null) return _installId!;
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_kInstall);
    if (id == null || !RegExp(r'^[A-Za-z0-9-]{16,64}$').hasMatch(id)) {
      final r = Random.secure();
      id = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
      id = '${id.substring(0, 8)}-${id.substring(8, 12)}-${id.substring(12, 16)}-${id.substring(16, 20)}-${id.substring(20)}';
      await prefs.setString(_kInstall, id);
    }
    return _installId = id;
  }

  // ---- cache -----------------------------------------------------------------

  /// Reads what was downloaded last time, so the app has content immediately
  /// and offline. Also applies the saved loan settings.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_kBaseUrl);
      if (savedUrl != null && _validUrl(savedUrl)) baseUrl = _trimSlash(savedUrl);
      final c = prefs.getString(_kConfig);
      if (c != null) {
        final decoded = jsonDecode(c);
        if (decoded is Map<String, dynamic>) config = RemoteConfig.fromJson(decoded);
      }
      final a = prefs.getString(_kArticles);
      if (a != null) {
        final decoded = jsonDecode(a);
        if (decoded is List) {
          articles = decoded.map(Article.tryParse).whereType<Article>().toList();
        }
      }
    } catch (e) {
      debugPrint('Could not read the saved server data: $e');
    }
    _applyLoanRules();
    notifyListeners();
  }

  void _applyLoanRules() =>
      LoanRules.apply(thresholds: config.thresholds, providers: config.providers);

  // ---- server address ----------------------------------------------------------

  static bool _validUrl(String s) {
    final u = Uri.tryParse(s.trim());
    return u != null && (u.scheme == 'http' || u.scheme == 'https') && u.host.isNotEmpty;
  }

  /// Is this something that could be a server address?
  static bool isValidUrl(String s) => _validUrl(s);

  /// Switches to another server address and remembers it on this phone.
  /// An empty text goes back to the address the app was built with.
  /// Returns false (and changes nothing) if the text is not a http(s) address.
  Future<bool> setBaseUrl(String text) async {
    final t = text.trim();
    final reset = t.isEmpty;
    if (!reset && !_validUrl(t)) return false;
    baseUrl = reset ? defaultBaseUrl : _trimSlash(t);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (reset) {
        await prefs.remove(_kBaseUrl);
      } else {
        await prefs.setString(_kBaseUrl, baseUrl);
      }
    } catch (e) {
      debugPrint('Could not save the server address: $e');
    }
    notifyListeners();
    return true;
  }

  /// Asks the server at [url] (or the current one) whether it is there and
  /// accepts this app's token.
  Future<bool> ping([String? url]) async {
    final base = _trimSlash((url ?? baseUrl).trim());
    if (!_validUrl(base) || token.isEmpty) return false;
    try {
      final res = await _client
          .get(Uri.parse('$base/app_config.php'), headers: await headers())
          .timeout(_timeout);
      if (res.statusCode != 200) return false;
      final j = jsonDecode(res.body);
      return j is Map && j['ok'] == true;
    } catch (e) {
      debugPrint('Server test failed: $e');
      return false;
    }
  }

  // ---- refresh ---------------------------------------------------------------

  Future<bool>? _refreshing;

  /// Downloads the latest settings, announcements and articles. Returns false
  /// (and keeps what is already saved) if the server cannot be reached.
  Future<bool> refresh() {
    if (!enabled) return Future.value(false);
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    try {
      final h = await headers();
      final cfgRes = await _client.get(uri('app_config.php'), headers: h).timeout(_timeout);
      if (cfgRes.statusCode != 200) return false;
      final cfgJson = jsonDecode(cfgRes.body);
      if (cfgJson is! Map<String, dynamic> || cfgJson['ok'] != true) return false;
      config = RemoteConfig.fromJson(cfgJson);
      _applyLoanRules();

      try {
        final artRes = await _client.get(uri('articles.php'), headers: h).timeout(_timeout);
        if (artRes.statusCode == 200) {
          final j = jsonDecode(artRes.body);
          if (j is Map && j['articles'] is List) {
            articles = (j['articles'] as List).map(Article.tryParse).whereType<Article>().toList();
          }
        }
      } catch (e) {
        debugPrint('Articles not refreshed: $e'); // keep the old ones
      }

      lastRefresh = DateTime.now();
      await _save();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Server not reachable: $e');
      return false;
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kConfig, jsonEncode(config.toJson()));
      await prefs.setString(_kArticles, jsonEncode([for (final a in articles) a.toJson()]));
    } catch (e) {
      debugPrint('Could not save the server data: $e');
    }
  }

  // ---- feedback ----------------------------------------------------------------

  Future<FeedbackResult> sendFeedback({
    required String message,
    String category = 'other',
    int? rating,
  }) async {
    if (!enabled) return FeedbackResult.notConfigured;
    final text = message.trim();
    if (text.length < 5) return FeedbackResult.tooShort;
    try {
      final res = await _client
          .post(
            uri('feedback.php'),
            headers: {...await headers(install: true), 'Content-Type': 'application/json'},
            body: jsonEncode({
              'message': text.length > 2000 ? text.substring(0, 2000) : text,
              'category': category,
              'rating': ?rating,
              'app_version': appVersion,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 201 || res.statusCode == 200) return FeedbackResult.sent;
      if (res.statusCode == 429) return FeedbackResult.rateLimited;
      if (res.statusCode == 422 || res.statusCode == 400) return FeedbackResult.rejected;
      return FeedbackResult.offline;
    } catch (e) {
      debugPrint('Feedback not sent: $e');
      return FeedbackResult.offline;
    }
  }

  // ---- announcements the user closed -------------------------------------------

  Future<Set<int>> dismissedAnnouncements() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_kDismissed) ?? const []).map(int.tryParse).whereType<int>().toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> dismissAnnouncement(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final now = await dismissedAnnouncements();
    // Only keep ids that still exist, so the list cannot grow forever.
    final alive = config.announcements.map((a) => a.id).toSet();
    final keep = {...now, id}.where((i) => alive.contains(i) || i == id);
    await prefs.setStringList(_kDismissed, keep.map((i) => '$i').toList());
    notifyListeners();
  }

  /// The announcement to show now: the newest one the user has not closed.
  Future<Announcement?> currentAnnouncement() async {
    final closed = await dismissedAnnouncements();
    for (final a in config.announcements) {
      if (!closed.contains(a.id)) return a;
    }
    return null;
  }
}
