import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartfinance/data/starter_articles.dart';
import 'package:smartfinance/models/remote_models.dart';
import 'package:smartfinance/pages/feedback_sheet.dart';
import 'package:smartfinance/pages/learn_page.dart';
import 'package:smartfinance/services/cloud.dart';
import 'package:smartfinance/theme/app_theme.dart';
import 'package:smartfinance/widgets/announcement_banner.dart';
import 'package:smartfinance/widgets/learn_teaser.dart';

ThemeData _theme() => buildAppTheme(textTheme: ThemeData.dark().textTheme);

Widget _app(Widget child) => MaterialApp(theme: _theme(), home: Scaffold(body: child));

Article _a(int id, String title, {String lang = 'en', String cat = 'Saving', int order = 100, String body = '## H\n\nSome text **bold**.\n\n- one\n- two'}) =>
    Article(id: id, title: title, summary: 'About $title', body: body, category: cat, language: lang, sortOrder: order);

Cloud _cloud({List<Article> articles = const [], RemoteConfig? config, http.Client? client}) {
  final c = Cloud(baseUrl: 'http://s.test/api', token: 't', client: client ?? MockClient((_) async => http.Response('{}', 404)));
  c.articles = articles;
  if (config != null) c.config = config;
  return c;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Announcement banner', () {
    RemoteConfig cfg(List<Map<String, Object>> anns) => RemoteConfig.fromJson({'announcements': anns});

    testWidgets('shows nothing when there is no announcement', (tester) async {
      await tester.pumpWidget(_app(AnnouncementBanner(cloud: _cloud())));
      await tester.pumpAndSettle();
      expect(find.byType(Icon), findsNothing);
    });

    testWidgets('shows the newest announcement', (tester) async {
      final c = _cloud(config: cfg([
        {'id': 2, 'title': 'Maintenance tonight', 'message': 'Back by 8am.', 'level': 'warning'},
        {'id': 1, 'title': 'Older', 'message': 'old'},
      ]));
      await tester.pumpWidget(_app(AnnouncementBanner(cloud: c)));
      await tester.pumpAndSettle();
      expect(find.text('Maintenance tonight'), findsOneWidget);
      expect(find.text('Back by 8am.'), findsOneWidget);
      expect(find.text('Older'), findsNothing);
    });

    testWidgets('closing it hides it, shows the next, and remembers', (tester) async {
      final c = _cloud(config: cfg([
        {'id': 2, 'title': 'First', 'message': 'one'},
        {'id': 1, 'title': 'Second', 'message': 'two'},
      ]));
      await tester.pumpWidget(_app(AnnouncementBanner(cloud: c)));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);

      // A fresh banner (the app reopened) shows the next one, not the closed one.
      await tester.pumpWidget(_app(AnnouncementBanner(cloud: c, key: UniqueKey())));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('appears when the server sends one later', (tester) async {
      final c = _cloud(client: MockClient((req) async {
        if (req.url.path.endsWith('app_config.php')) {
          return http.Response(
              jsonEncode({'ok': true, 'announcements': [{'id': 9, 'title': 'Hello!', 'message': 'New feature'}]}), 200);
        }
        return http.Response('{"ok":true,"articles":[]}', 200);
      }));
      await tester.pumpWidget(_app(AnnouncementBanner(cloud: c)));
      await tester.pumpAndSettle();
      expect(find.text('Hello!'), findsNothing);
      await tester.runAsync(() => c.refresh());
      await tester.pumpAndSettle();
      expect(find.text('Hello!'), findsOneWidget);
    });
  });

  group('Learn', () {
    testWidgets('shows the built-in articles when the server has sent none', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: LearnPage(cloud: _cloud())));
      await tester.pumpAndSettle();
      expect(find.text(starterArticles.first.title), findsOneWidget);
    });

    testWidgets('shows the server\'s articles instead, in the admin\'s order', (tester) async {
      final c = _cloud(articles: [_a(2, 'Second one', order: 20), _a(1, 'First one', order: 10)]);
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: LearnPage(cloud: c)));
      await tester.pumpAndSettle();
      expect(find.text(starterArticles.first.title), findsNothing);
      final first = tester.getTopLeft(find.text('First one')).dy;
      final second = tester.getTopLeft(find.text('Second one')).dy;
      expect(first, lessThan(second));
    });

    testWidgets('filters by language and remembers the choice', (tester) async {
      final c = _cloud(articles: [_a(1, 'English one'), _a(2, 'Satu Malay', lang: 'ms')]);
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: LearnPage(cloud: c)));
      await tester.pumpAndSettle();
      expect(find.text('English one'), findsOneWidget);
      expect(find.text('Satu Malay'), findsOneWidget);

      await tester.tap(find.text('Bahasa Malaysia'));
      await tester.pumpAndSettle();
      expect(find.text('English one'), findsNothing);
      expect(find.text('Satu Malay'), findsOneWidget);

      await tester.pumpWidget(MaterialApp(theme: _theme(), home: LearnPage(cloud: c, key: UniqueKey())));
      await tester.pumpAndSettle();
      expect(find.text('English one'), findsNothing, reason: 'the choice should be remembered');
    });

    testWidgets('filters by topic', (tester) async {
      final c = _cloud(articles: [_a(1, 'Save more', cat: 'Saving'), _a(2, 'Plan it', cat: 'Budgeting')]);
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: LearnPage(cloud: c)));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Budgeting'));
      await tester.pumpAndSettle();
      expect(find.text('Plan it'), findsOneWidget);
      expect(find.text('Save more'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Every topic'));
      await tester.pumpAndSettle();
      expect(find.text('Save more'), findsOneWidget);
    });

    testWidgets('says so when a language has nothing', (tester) async {
      final c = _cloud(articles: [_a(1, 'Only English')]);
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: LearnPage(cloud: c)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bahasa Malaysia'));
      await tester.pumpAndSettle();
      expect(find.text('Nothing here yet.'), findsOneWidget);
    });

    testWidgets('opening an article shows its title, headings, bullets and bold', (tester) async {
      final c = _cloud(articles: [_a(1, 'A good read')]);
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: LearnPage(cloud: c)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A good read'));
      await tester.pumpAndSettle();

      expect(find.text('A good read'), findsOneWidget);
      expect(find.text('H'), findsOneWidget); // the heading
      expect(find.text('one'), findsOneWidget); // bullets
      expect(find.text('two'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('Some text bold.')),
          findsOneWidget);
      expect(find.textContaining('not licensed financial advice'), findsOneWidget);
    });

    testWidgets('a Malay article gets the Malay note', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: ArticlePage(article: _a(1, 'Tajuk', lang: 'ms'))));
      await tester.pumpAndSettle();
      expect(find.textContaining('bukan nasihat kewangan'), findsOneWidget);
    });

    testWidgets('a damaged article body never crashes the page', (tester) async {
      final weird = _a(1, 'Weird', body: '**unclosed\n- \n##\n\n\n****\n## ');
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: ArticlePage(article: weird)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Weird'), findsOneWidget);
    });

    testWidgets('pull to refresh fetches from the server', (tester) async {
      var configCalls = 0;
      final c = _cloud(client: MockClient((req) async {
        if (req.url.path.endsWith('app_config.php')) {
          configCalls++;
          return http.Response('{"ok":true}', 200);
        }
        return http.Response(
            jsonEncode({'ok': true, 'articles': [{'id': 5, 'title': 'Fresh from server', 'body': 'Body', 'language': 'en'}]}), 200);
      }));
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: LearnPage(cloud: c)));
      await tester.pumpAndSettle();
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
      expect(configCalls, 1);
      expect(find.text('Fresh from server'), findsOneWidget);
    });
  });

  group('Tip of the day', () {
    test('goes round the list one a day', () {
      final list = [_a(1, 'a'), _a(2, 'b'), _a(3, 'c')];
      final d0 = DateTime(2026, 5, 10, 9);
      final today = tipOfTheDay(list, d0)!;
      final tomorrow = tipOfTheDay(list, d0.add(const Duration(days: 1)))!;
      expect(tomorrow.id, isNot(today.id));
      expect(tipOfTheDay(list, d0.add(const Duration(days: 3)))!.id, today.id);
      // Any time of day is the same tip.
      expect(tipOfTheDay(list, DateTime(2026, 5, 10, 23, 59))!.id, today.id);
      expect(tipOfTheDay(list, DateTime(2026, 5, 10, 0, 1))!.id, today.id);
    });

    test('nothing to show with no articles', () {
      expect(tipOfTheDay(const [], DateTime(2026, 1, 1)), isNull);
    });

    testWidgets('the Home card shows a tip and opens it', (tester) async {
      final c = _cloud(articles: [_a(1, 'Only tip')]);
      await tester.pumpWidget(_app(LearnTeaser(cloud: c, today: DateTime(2026, 5, 10))));
      await tester.pumpAndSettle();
      expect(find.text('Tip of the day'), findsOneWidget);
      expect(find.text('Only tip'), findsOneWidget);
      await tester.tap(find.text('Only tip'));
      await tester.pumpAndSettle();
      expect(find.text('Some text bold.', findRichText: true), findsOneWidget);
    });
  });

  group('Feedback form', () {
    Future<List<http.Request>> open(WidgetTester tester, int status) async {
      final seen = <http.Request>[];
      final c = Cloud(baseUrl: 'http://s.test/api', token: 't', client: MockClient((req) async {
        seen.add(req);
        return http.Response('{}', status);
      }));
      await tester.pumpWidget(MaterialApp(theme: _theme(), home: Scaffold(body: FeedbackSheet(cloud: c))));
      await tester.pumpAndSettle();
      return seen;
    }

    testWidgets('a short message is not sent and the user is told', (tester) async {
      final seen = await open(tester, 201);
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(find.textContaining('at least 5 characters'), findsOneWidget);
      expect(seen, isEmpty);
    });

    testWidgets('sends the chosen type, text and rating', (tester) async {
      final seen = await open(tester, 201);
      await tester.tap(find.text('Problem'));
      await tester.enterText(find.byType(TextField), 'The loan list is slow to open');
      await tester.tap(find.byTooltip('4 stars'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();

      final body = jsonDecode(seen.single.body) as Map;
      expect(body['category'], 'bug');
      expect(body['message'], 'The loan list is slow to open');
      expect(body['rating'], 4);
    });

    testWidgets('tapping the chosen star again clears the rating', (tester) async {
      final seen = await open(tester, 201);
      await tester.enterText(find.byType(TextField), 'Works without a rating');
      await tester.tap(find.byTooltip('3 stars'));
      await tester.pump();
      await tester.tap(find.byTooltip('3 stars'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect((jsonDecode(seen.single.body) as Map).containsKey('rating'), isFalse);
    });

    testWidgets('shows a friendly message for each kind of failure', (tester) async {
      for (final (status, text) in [
        (429, 'try again tomorrow'),
        (422, 'could not accept'),
        (500, "Couldn't reach the server"),
      ]) {
        await open(tester, status);
        await tester.enterText(find.byType(TextField), 'This should fail nicely');
        await tester.tap(find.widgetWithText(FilledButton, 'Send'));
        await tester.pumpAndSettle();
        expect(find.textContaining(text), findsOneWidget, reason: 'status $status');
        // The message is kept so it can be sent again.
        expect(find.text('This should fail nicely'), findsOneWidget);
      }
    });

    testWidgets('closes and says thanks when it is sent', (tester) async {
      final c = Cloud(baseUrl: 'http://s.test/api', token: 't', client: MockClient((_) async => http.Response('{}', 201)));
      await tester.pumpWidget(MaterialApp(
        theme: _theme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showFeedbackSheet(context, cloud: c),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Thanks for the app!');
      await tester.tap(find.widgetWithText(FilledButton, 'Send'));
      await tester.pumpAndSettle();
      expect(find.byType(FeedbackSheet), findsNothing);
      expect(find.textContaining('Thank you'), findsOneWidget);
    });
  });
}
