import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartfinance/models/remote_models.dart';
import 'package:smartfinance/services/cloud.dart';
import 'package:smartfinance/services/gemini_service.dart';

const _base = 'http://server.test/api';
const _token = 'tok123';

/// What Gemini answers: the model's text (here a JSON string) in the usual place.
http.Response _gemini(Map<String, dynamic> answer, [int status = 200]) => http.Response(
    jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': jsonEncode(answer)}
            ]
          }
        }
      ]
    }),
    status);

http.Response _refusal(String code, int status) =>
    http.Response(jsonEncode({'ok': false, 'error': code, 'message': 'nope'}), status);

final _entry = {
  'title': 'Nasi Lemak',
  'amount': 8.0,
  'type': 'expense',
  'category': 'Food',
  'date': '2026-12-01',
  'wallet': null,
  'note': '',
  'paymentMethod': 'qr',
};

Future<Map<String, dynamic>?> _quick(GeminiService g) => g.parseQuickEntry(
      'makan nasi lemak 8 ringgit',
      expenseCategories: const ['Food', 'Transport'],
      incomeCategories: const ['Salary'],
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => GeminiService.lastFailure = AiFailure.none);

  Cloud cloudWith(http.Client client, {List<String> models = const []}) {
    final c = Cloud(baseUrl: _base, token: _token, client: client);
    if (models.isNotEmpty) {
      c.config = RemoteConfig.fromJson({'ai_models': models});
    }
    return c;
  }

  group('through the server', () {
    test('requests go to the proxy with the token, install id and task', () async {
      final seen = <http.Request>[];
      final client = MockClient((req) async {
        seen.add(req);
        return _gemini(_entry);
      });
      final cloud = cloudWith(client);
      final result = await _quick(GeminiService(client: client, cloud: cloud));

      expect(result!['amount'], 8.0);
      expect(result['paymentMethod'], 'qr');

      final req = seen.single;
      expect(req.method, 'POST');
      expect(req.url.path, '/api/gemini.php');
      expect(req.url.queryParameters['model'], GeminiService.models.first);
      expect(req.headers['X-App-Token'], _token);
      expect(req.headers['X-Install-Id'], await cloud.installId());
      expect(req.headers['X-Task'], 'quick_entry');
      expect(req.headers['Content-Type'], contains('application/json'));
      // The app's own key is never sent to the server, and the server's key is
      // never needed here.
      expect(req.headers.keys.map((k) => k.toLowerCase()), isNot(contains('x-goog-api-key')));
      // The request body is the normal Gemini request.
      final body = jsonDecode(req.body) as Map;
      expect(body['contents'], isA<List>());
      expect(jsonEncode(body), contains('makan nasi lemak 8 ringgit'));
    });

    test('each feature reports its own task name', () async {
      final tasks = <String>[];
      final client = MockClient((req) async {
        tasks.add(req.headers['X-Task'] ?? '');
        return _gemini({'answer': 'hi', 'dataUsed': [], 'limitations': ''});
      });
      final g = GeminiService(client: client, cloud: cloudWith(client));
      await g.chatWithData('hello', const []);
      await g.generateText('hello');
      expect(tasks, ['chat', 'other']);
    });

    test('the coach is told which language to answer in', () async {
      final prompts = <String>[];
      final client = MockClient((req) async {
        prompts.add(jsonEncode(jsonDecode(req.body)));
        return _gemini({'answer': 'hi', 'dataUsed': [], 'limitations': ''});
      });
      final g = GeminiService(client: client, cloud: cloudWith(client));
      await g.chatWithData('How much on food?', const []);
      await g.chatWithData('Berapa saya belanja bulan ini?', const []);
      expect(prompts[0], contains('is in English'));
      expect(prompts[1], contains('is in Bahasa Malaysia'));
    });

    test('the models the server allows are the ones asked for', () async {
      final asked = <String>[];
      final client = MockClient((req) async {
        asked.add(req.url.queryParameters['model']!);
        return http.Response('{}', 404); // forces a move to the next model
      });
      final g = GeminiService(client: client, cloud: cloudWith(client, models: ['srv-a', 'srv-b']));
      await _quick(g);
      expect(asked, ['srv-a', 'srv-b']);
    });

    test('with no list from the server, the built-in models are used', () async {
      final asked = <String>[];
      final client = MockClient((req) async {
        asked.add(req.url.queryParameters['model']!);
        return http.Response('{}', 404);
      });
      await _quick(GeminiService(client: client, cloud: cloudWith(client)));
      expect(asked, GeminiService.models);
    });

    test('a refusal by the server is final: one request, and the reason is kept',
        () async {
      final cases = {
        'rate_limited': (429, AiFailure.rateLimited),
        'daily_limit': (429, AiFailure.dailyLimit),
        'ai_disabled': (503, AiFailure.switchedOff),
        'ai_not_configured': (503, AiFailure.notConfigured),
        'unauthorized': (401, AiFailure.unavailable),
        'model_not_allowed': (400, AiFailure.unavailable),
      };
      for (final e in cases.entries) {
        var calls = 0;
        final client = MockClient((_) async {
          calls++;
          return _refusal(e.key, e.value.$1);
        });
        final result = await _quick(GeminiService(client: client, cloud: cloudWith(client)));
        expect(result, isNull, reason: e.key);
        expect(calls, 1, reason: '${e.key} should not be retried or sent to another model');
        expect(GeminiService.lastFailure, e.value.$2, reason: e.key);
      }
    });

    test('when the server has switched the AI off, no request is made', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return _gemini(_entry);
      });
      final cloud = cloudWith(client)
        ..config = RemoteConfig.fromJson({'ai_enabled': false, 'ai_reason': 'switched_off'});
      expect(cloud.aiBlocked, isTrue);
      expect(await _quick(GeminiService(client: client, cloud: cloud)), isNull);
      expect(calls, 0);
      expect(GeminiService.lastFailure, AiFailure.switchedOff);
    });

    test('a success clears an earlier failure', () async {
      GeminiService.lastFailure = AiFailure.rateLimited;
      final client = MockClient((_) async => _gemini(_entry));
      await _quick(GeminiService(client: client, cloud: cloudWith(client)));
      expect(GeminiService.lastFailure, AiFailure.none);
    });

    test('an overloaded Google (an object in "error") is retried, unlike our refusals',
        () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response(
            jsonEncode({'error': {'code': 503, 'message': 'overloaded'}}), 503);
      });
      final g = GeminiService(client: client, cloud: cloudWith(client, models: ['only']));
      expect(await _quick(g), isNull);
      expect(calls, 2, reason: 'two attempts on the one model');
      expect(GeminiService.lastFailure, AiFailure.unavailable);
    });

    test('is configured as soon as a server is set up, with no key', () {
      final client = MockClient((_) async => http.Response('', 200));
      expect(GeminiService(client: client, cloud: cloudWith(client), apiKey: '').isConfigured, isTrue);
    });
  });

  group('direct to Google (no server)', () {
    test('uses Google and the app\'s own key', () async {
      final seen = <http.Request>[];
      final client = MockClient((req) async {
        seen.add(req);
        return _gemini(_entry);
      });
      final noServer = Cloud(baseUrl: '', token: '', client: client);
      final g = GeminiService(client: client, cloud: noServer, apiKey: 'my-key');
      expect(g.isConfigured, isTrue);
      expect(await _quick(g), isNotNull);

      final req = seen.single;
      expect(req.url.host, 'generativelanguage.googleapis.com');
      expect(req.url.path, '/v1beta/models/${GeminiService.models.first}:generateContent');
      expect(req.headers['x-goog-api-key'], 'my-key');
      expect(req.headers.keys.map((k) => k.toLowerCase()), isNot(contains('x-app-token')));
      expect(req.headers.keys.map((k) => k.toLowerCase()), isNot(contains('x-install-id')));
    });

    test('with neither a key nor a server it is not configured and asks nothing',
        () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return _gemini(_entry);
      });
      final g = GeminiService(
          client: client, cloud: Cloud(baseUrl: '', token: '', client: client), apiKey: '');
      expect(g.isConfigured, isFalse);
      expect(await _quick(g), isNull);
      expect(calls, 0);
    });
  });
}
