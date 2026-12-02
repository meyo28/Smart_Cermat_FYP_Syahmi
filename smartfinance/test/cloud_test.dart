import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartfinance/models/loan.dart';
import 'package:smartfinance/services/cloud.dart';

const _base = 'http://server.test/api';
const _token = 'tok123';

String _configJson({bool ai = true, List<Map<String, Object>>? anns, Object? thresholds}) => jsonEncode({
      'ok': true,
      'ai_enabled': ai,
      'ai_reason': ai ? 'ok' : 'switched_off',
      'ai_models': ['model-a', 'model-b'],
      'loan_thresholds': thresholds ?? {'watch': 0.25, 'high': 0.4, 'bnpl_count': 4},
      'loan_providers': [
        {'name': 'Atome', 'bnpl': true, 'installments': 3},
        {'name': 'Car', 'bnpl': false, 'installments': 60},
      ],
      'announcements': anns ??
          [
            {'id': 5, 'title': 'Maintenance', 'message': 'Short break tonight.', 'level': 'warning'},
          ],
    });

String _articlesJson() => jsonEncode({
      'ok': true,
      'articles': [
        {'id': 1, 'title': 'A', 'summary': 's', 'body': 'Body A', 'category': 'Saving', 'language': 'en', 'sort_order': 1},
        {'id': 2, 'title': 'B', 'summary': 's', 'body': 'Body B', 'category': 'Budgeting', 'language': 'ms', 'sort_order': 2},
      ],
    });

/// A fake server: app_config.php and articles.php, with switches for failures.
class _Server {
  int configStatus = 200;
  int articlesStatus = 200;
  String configBody = _configJson();
  String articlesBody = _articlesJson();
  bool unreachable = false;
  final requests = <http.Request>[];

  http.Client get client => MockClient((req) async {
        requests.add(req);
        if (unreachable) throw http.ClientException('no network');
        if (req.url.path.endsWith('app_config.php')) {
          return http.Response(configBody, configStatus);
        }
        if (req.url.path.endsWith('articles.php')) {
          return http.Response(articlesBody, articlesStatus);
        }
        return http.Response('{"ok":false}', 404);
      });
}

Cloud _cloud(_Server s, {String base = _base, String token = _token}) =>
    Cloud(baseUrl: base, token: token, client: s.client);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(LoanRules.reset);

  group('is it set up?', () {
    test('needs both a server address and a token', () {
      expect(Cloud(baseUrl: '', token: '').enabled, isFalse);
      expect(Cloud(baseUrl: _base, token: '').enabled, isFalse);
      expect(Cloud(baseUrl: '', token: _token).enabled, isFalse);
      expect(Cloud(baseUrl: _base, token: _token).enabled, isTrue);
    });

    test('a trailing slash on the address is ignored', () {
      final c = Cloud(baseUrl: '$_base/', token: _token);
      expect(c.uri('app_config.php').toString(), '$_base/app_config.php');
    });

    test('without a server nothing is requested and nothing breaks', () async {
      final s = _Server();
      final c = Cloud(baseUrl: '', token: '', client: s.client);
      expect(await c.refresh(), isFalse);
      expect(await c.sendFeedback(message: 'Hello there'), FeedbackResult.notConfigured);
      expect(s.requests, isEmpty);
      expect(c.aiBlocked, isFalse);
    });
  });

  group('server address typed in the app', () {
    const other = 'http://192.168.1.20/FYP1/admin/api';

    test('switches to the new address and remembers it for the next launch', () async {
      final c = _cloud(_Server());
      expect(await c.setBaseUrl('$other/ '), isTrue);
      expect(c.baseUrl, other);
      expect(c.usingCustomUrl, isTrue);
      expect(c.uri('app_config.php').toString(), '$other/app_config.php');

      final next = _cloud(_Server());
      await next.load();
      expect(next.baseUrl, other);
    });

    test('rejects text that is not an http(s) address and changes nothing', () async {
      final c = _cloud(_Server());
      for (final bad in ['192.168.1.20', 'ftp://x/y', 'http://', 'not a url']) {
        expect(await c.setBaseUrl(bad), isFalse, reason: bad);
      }
      expect(c.baseUrl, _base);
      expect(c.usingCustomUrl, isFalse);
    });

    test('empty text goes back to the built-in address', () async {
      final c = _cloud(_Server());
      await c.setBaseUrl(other);
      expect(await c.setBaseUrl(''), isTrue);
      expect(c.baseUrl, _base);
      final next = _cloud(_Server());
      await next.load();
      expect(next.baseUrl, _base);
    });

    test('a damaged saved address is ignored', () async {
      SharedPreferences.setMockInitialValues({'cloud_base_url': 'junk'});
      final c = _cloud(_Server());
      await c.load();
      expect(c.baseUrl, _base);
    });

    test('refresh goes to the new address', () async {
      final s = _Server();
      final c = _cloud(s);
      await c.setBaseUrl(other);
      expect(await c.refresh(), isTrue);
      expect(s.requests.first.url.toString(), startsWith(other));
    });

    test('ping says whether the server answers', () async {
      final s = _Server();
      final c = _cloud(s);
      expect(await c.ping(other), isTrue);
      expect(s.requests.single.url.toString(), '$other/app_config.php');
      s.unreachable = true;
      expect(await c.ping(), isFalse);
      s.unreachable = false;
      s.configStatus = 401;
      expect(await c.ping(), isFalse);
      expect(await c.ping('nonsense'), isFalse);
      expect(await Cloud(baseUrl: _base, token: '', client: s.client).ping(), isFalse);
    });

    test('the address screen needs a token in the build', () {
      expect(Cloud(baseUrl: '', token: _token).hasToken, isTrue);
      expect(Cloud(baseUrl: _base, token: '').hasToken, isFalse);
    });
  });

  group('install id', () {
    test('is a valid random code, made once and kept', () async {
      final a = Cloud(baseUrl: _base, token: _token);
      final id = await a.installId();
      expect(id, matches(RegExp(r'^[A-Za-z0-9-]{16,64}$')));
      expect(await a.installId(), id);
      // A later launch of the app finds the same one.
      expect(await Cloud(baseUrl: _base, token: _token).installId(), id);
    });

    test('is different on a different phone', () async {
      final a = await Cloud(baseUrl: _base, token: _token).installId();
      SharedPreferences.setMockInitialValues({});
      final b = await Cloud(baseUrl: _base, token: _token).installId();
      expect(a, isNot(b));
    });

    test('a damaged saved value is replaced', () async {
      SharedPreferences.setMockInitialValues({'cloud_install_id': 'bad value!'});
      final id = await Cloud(baseUrl: _base, token: _token).installId();
      expect(id, matches(RegExp(r'^[A-Za-z0-9-]{16,64}$')));
    });
  });

  group('refresh', () {
    test('downloads settings and articles and applies the loan rules', () async {
      final s = _Server();
      final c = _cloud(s);
      expect(await c.refresh(), isTrue);

      expect(c.config.fetched, isTrue);
      expect(c.config.aiModels, ['model-a', 'model-b']);
      expect(c.articles.map((a) => a.title), ['A', 'B']);
      expect(c.config.announcements.single.title, 'Maintenance');
      expect(c.lastRefresh, isNotNull);

      expect(LoanRules.thresholds.bnplCount, 4);
      expect(LoanRules.thresholds.high, 0.4);
      expect(isBnplProvider('Atome'), isTrue);
      expect(isBnplProvider('Car'), isFalse);
      expect(loanProviders.map((p) => p.name), ['Atome', 'Car']);
    });

    test('sends the app token on every request', () async {
      final s = _Server();
      await _cloud(s).refresh();
      expect(s.requests.length, 2);
      for (final r in s.requests) {
        expect(r.headers['X-App-Token'], _token);
        expect(r.method, 'GET');
      }
    });

    test('tells listeners when something changed', () async {
      final c = _cloud(_Server());
      var calls = 0;
      c.addListener(() => calls++);
      await c.refresh();
      expect(calls, greaterThan(0));
    });

    test('two refreshes at once make one round of requests', () async {
      final s = _Server();
      final c = _cloud(s);
      final results = await Future.wait([c.refresh(), c.refresh(), c.refresh()]);
      expect(results, [true, true, true]);
      expect(s.requests.length, 2);
      await c.refresh(); // a later one is a new request
      expect(s.requests.length, 4);
    });

    test('works offline afterwards: the last data is saved on the phone', () async {
      final s = _Server();
      await _cloud(s).refresh();
      LoanRules.reset();

      // The app is restarted with no network.
      final offline = _Server()..unreachable = true;
      final c = _cloud(offline);
      expect(c.articles, isEmpty);
      await c.load();
      expect(c.articles.length, 2);
      expect(c.config.announcements.length, 1);
      expect(LoanRules.thresholds.bnplCount, 4, reason: 'saved rules are applied at start');
      expect(await c.refresh(), isFalse);
      expect(c.articles.length, 2, reason: 'a failed refresh keeps what was saved');
    });

    test('failures keep the existing data', () async {
      final s = _Server();
      final c = _cloud(s);
      await c.refresh();

      for (final breakIt in <void Function()>[
        () => s.unreachable = true,
        () {
          s.unreachable = false;
          s.configStatus = 500;
        },
        () {
          s.configStatus = 200;
          s.configBody = 'not json';
        },
        () => s.configBody = '{"ok":false}',
        () => s.configBody = '[1,2]',
      ]) {
        breakIt();
        expect(await c.refresh(), isFalse);
        expect(c.articles.length, 2);
        expect(c.config.announcements.length, 1);
        expect(LoanRules.thresholds.bnplCount, 4);
      }
    });

    test('if only the articles fail, the new settings still count', () async {
      final s = _Server();
      final c = _cloud(s);
      await c.refresh();
      s.configBody = _configJson(thresholds: {'watch': 0.1, 'high': 0.2, 'bnpl_count': 2});
      s.articlesStatus = 500;
      expect(await c.refresh(), isTrue);
      expect(LoanRules.thresholds.bnplCount, 2);
      expect(c.articles.length, 2);
    });

    test('bad settings from the server never replace the safe ones', () async {
      final s = _Server()
        ..configBody = _configJson(thresholds: {'watch': 0.9, 'high': 0.1, 'bnpl_count': 0});
      await _cloud(s).refresh();
      expect(LoanRules.thresholds.bnplCount, 3);
      expect(LoanRules.thresholds.watch, 0.20);
    });

    test('damaged saved data is ignored', () async {
      SharedPreferences.setMockInitialValues({
        'cloud_config': '{{{ nope',
        'cloud_articles': '"a string"',
      });
      final c = _cloud(_Server());
      await c.load();
      expect(c.articles, isEmpty);
      expect(c.config.fetched, isFalse);
    });
  });

  group('AI switch', () {
    test('is not blocked until the server says so', () async {
      final s = _Server();
      final c = _cloud(s);
      expect(c.aiBlocked, isFalse);
      await c.refresh();
      expect(c.aiBlocked, isFalse);
      s.configBody = _configJson(ai: false);
      await c.refresh();
      expect(c.aiBlocked, isTrue);
      s.configBody = _configJson(ai: true);
      await c.refresh();
      expect(c.aiBlocked, isFalse);
    });
  });

  group('feedback', () {
    late List<http.Request> sent;
    Cloud cloudReplying(int status) {
      sent = [];
      return Cloud(
        baseUrl: _base,
        token: _token,
        client: MockClient((req) async {
          sent.add(req);
          return http.Response('{}', status);
        }),
      );
    }

    test('is sent with the token, install id and details', () async {
      final c = cloudReplying(201);
      final r = await c.sendFeedback(message: '  Great app!  ', category: 'idea', rating: 5);
      expect(r, FeedbackResult.sent);
      final req = sent.single;
      expect(req.method, 'POST');
      expect(req.url.toString(), '$_base/feedback.php');
      expect(req.headers['X-App-Token'], _token);
      expect(req.headers['X-Install-Id'], await c.installId());
      expect(req.headers['Content-Type'], contains('application/json'));
      final body = jsonDecode(req.body) as Map;
      expect(body['message'], 'Great app!');
      expect(body['category'], 'idea');
      expect(body['rating'], 5);
      expect(body['app_version'], appVersion);
    });

    test('leaves the rating out when there is none', () async {
      final c = cloudReplying(201);
      await c.sendFeedback(message: 'No rating here');
      expect((jsonDecode(sent.single.body) as Map).containsKey('rating'), isFalse);
    });

    test('too-short messages are not sent at all', () async {
      final c = cloudReplying(201);
      expect(await c.sendFeedback(message: ' hi '), FeedbackResult.tooShort);
      expect(sent, isEmpty);
    });

    test('very long messages are cut to what the server accepts', () async {
      final c = cloudReplying(201);
      await c.sendFeedback(message: 'x' * 3000);
      expect(((jsonDecode(sent.single.body) as Map)['message'] as String).length, 2000);
    });

    test('server answers map to clear results', () async {
      expect(await cloudReplying(429).sendFeedback(message: 'Hello there'), FeedbackResult.rateLimited);
      expect(await cloudReplying(422).sendFeedback(message: 'Hello there'), FeedbackResult.rejected);
      expect(await cloudReplying(400).sendFeedback(message: 'Hello there'), FeedbackResult.rejected);
      expect(await cloudReplying(500).sendFeedback(message: 'Hello there'), FeedbackResult.offline);
      expect(await cloudReplying(401).sendFeedback(message: 'Hello there'), FeedbackResult.offline);
    });

    test('no network is reported, not thrown', () async {
      final c = Cloud(
          baseUrl: _base,
          token: _token,
          client: MockClient((_) async => throw http.ClientException('down')));
      expect(await c.sendFeedback(message: 'Hello there'), FeedbackResult.offline);
    });
  });

  group('announcements the user closed', () {
    test('the first one not closed is shown, and closing it moves on', () async {
      final s = _Server()
        ..configBody = _configJson(anns: [
          {'id': 11, 'title': 'New', 'message': 'newest'},
          {'id': 10, 'title': 'Old', 'message': 'older'},
        ]);
      final c = _cloud(s);
      await c.refresh();
      expect((await c.currentAnnouncement())!.id, 11);
      await c.dismissAnnouncement(11);
      expect((await c.currentAnnouncement())!.id, 10);
      await c.dismissAnnouncement(10);
      expect(await c.currentAnnouncement(), isNull);
    });

    test('closing is remembered after a restart', () async {
      final s = _Server();
      final c = _cloud(s);
      await c.refresh();
      await c.dismissAnnouncement(5);

      final restarted = _cloud(s);
      await restarted.load();
      expect(await restarted.currentAnnouncement(), isNull);
    });

    test('a new announcement still shows after one was closed', () async {
      final s = _Server();
      final c = _cloud(s);
      await c.refresh();
      await c.dismissAnnouncement(5);
      s.configBody = _configJson(anns: [
        {'id': 6, 'title': 'Another', 'message': 'fresh'}
      ]);
      await c.refresh();
      expect((await c.currentAnnouncement())!.id, 6);
    });

    test('the closed list does not grow forever', () async {
      final s = _Server();
      final c = _cloud(s);
      await c.refresh();
      await c.dismissAnnouncement(5);
      // 5 is gone from the server; closing 6 drops it from the saved list.
      s.configBody = _configJson(anns: [
        {'id': 6, 'title': 'x', 'message': 'y'}
      ]);
      await c.refresh();
      await c.dismissAnnouncement(6);
      expect(await c.dismissedAnnouncements(), {6});
    });

    test('with no announcements there is nothing to show', () async {
      expect(await _cloud(_Server()).currentAnnouncement(), isNull);
    });
  });
}
