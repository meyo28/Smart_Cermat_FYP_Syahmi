import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/loan.dart';
import 'package:smartfinance/models/remote_models.dart';

void main() {
  tearDown(LoanRules.reset);

  group('Announcement', () {
    test('parses a good one', () {
      final a = Announcement.tryParse(
          {'id': 3, 'title': 'Hello', 'message': 'World', 'level': 'warning'})!;
      expect(a.id, 3);
      expect(a.level, AnnouncementLevel.warning);
    });

    test('unknown level becomes info', () {
      final a = Announcement.tryParse(
          {'id': 1, 'title': 't', 'message': 'm', 'level': 'neon'})!;
      expect(a.level, AnnouncementLevel.info);
    });

    test('is rejected when something important is missing or wrong', () {
      for (final bad in <Object?>[
        null,
        'text',
        {'id': 1, 'title': '', 'message': 'm'},
        {'id': 1, 'title': 't', 'message': '   '},
        {'id': 'x', 'title': 't', 'message': 'm'},
        {'id': 1.5, 'title': 't', 'message': 'm'},
        {'title': 't', 'message': 'm'},
      ]) {
        expect(Announcement.tryParse(bad), isNull, reason: '$bad');
      }
    });
  });

  group('Article', () {
    Map<String, dynamic> json({String body = 'Some words here.'}) => {
          'id': 7,
          'title': ' Title ',
          'summary': 'Sum',
          'body': body,
          'category': 'Saving',
          'language': 'ms',
          'sort_order': 20,
        };

    test('parses and tidies', () {
      final a = Article.tryParse(json())!;
      expect(a.title, 'Title');
      expect(a.language, 'ms');
      expect(a.category, 'Saving');
      expect(a.sortOrder, 20);
    });

    test('unknown language becomes English and missing extras get defaults', () {
      final a = Article.tryParse({'id': 1, 'title': 't', 'body': 'b', 'language': 'fr'})!;
      expect(a.language, 'en');
      expect(a.category, 'Money Basics');
      expect(a.sortOrder, 100);
      expect(a.summary, '');
    });

    test('is rejected without a title or a body', () {
      expect(Article.tryParse({'id': 1, 'title': '', 'body': 'b'}), isNull);
      expect(Article.tryParse({'id': 1, 'title': 't', 'body': '  \n '}), isNull);
      expect(Article.tryParse({'title': 't', 'body': 'b'}), isNull);
      expect(Article.tryParse(42), isNull);
    });

    test('reading time is about 200 words a minute, at least 1', () {
      expect(Article.tryParse(json(body: 'one two'))!.readMinutes, 1);
      expect(Article.tryParse(json(body: List.filled(200, 'w').join(' ')))!.readMinutes, 1);
      expect(Article.tryParse(json(body: List.filled(201, 'w').join(' ')))!.readMinutes, 2);
      expect(Article.tryParse(json(body: List.filled(900, 'w').join(' ')))!.readMinutes, 5);
    });

    test('round trips through JSON', () {
      final a = Article.tryParse(json())!;
      final b = Article.tryParse(a.toJson())!;
      expect(b.id, a.id);
      expect(b.title, a.title);
      expect(b.body, a.body);
      expect(b.language, a.language);
    });
  });

  group('LoanThresholds.tryParse', () {
    Object? t(num w, num h, num c) => {'watch': w, 'high': h, 'bnpl_count': c};

    test('accepts sensible values', () {
      final x = LoanThresholds.tryParse(t(0.25, 0.4, 4))!;
      expect((x.watch, x.high, x.bnplCount), (0.25, 0.4, 4));
      expect(LoanThresholds.tryParse(t(0.5, 1, 20)), isNotNull);
    });

    test('rejects nonsense so the safe defaults stay', () {
      for (final bad in <Object?>[
        null,
        'x',
        t(0.5, 0.4, 3), // watch above high
        t(0.3, 0.3, 3), // equal
        t(0, 0.4, 3),
        t(1, 1, 3),
        t(0.2, 1.5, 3),
        t(0.2, 0.4, 0),
        t(0.2, 0.4, 21),
        t(0.2, 0.4, 2.5),
        {'watch': 'a', 'high': 0.4, 'bnpl_count': 3},
        {'watch': 0.2, 'high': 0.4},
      ]) {
        expect(LoanThresholds.tryParse(bad), isNull, reason: '$bad');
      }
    });
  });

  group('LoanRules.tryParseProviders', () {
    Map<String, Object> p(String n, int i, [bool b = true]) =>
        {'name': n, 'bnpl': b, 'installments': i};

    test('accepts a good list', () {
      final list = LoanRules.tryParseProviders([p('Atome', 3), p('Car', 60, false)])!;
      expect(list.map((e) => e.name), ['Atome', 'Car']);
      expect(list[0].bnpl, isTrue);
      expect(list[1].bnpl, isFalse);
      expect(list[1].defaultInstallments, 60);
    });

    test('rejects a list with any bad entry', () {
      for (final bad in <Object?>[
        null,
        'x',
        <Object>[],
        [p('', 3)],
        [p('Atome', 0)],
        [p('Atome', 361)],
        [p('Atome', 3), p('atome', 4)], // same name twice
        [p('x' * 31, 3)],
        ['not a map'],
        List.generate(13, (i) => p('P$i', 3)),
      ]) {
        expect(LoanRules.tryParseProviders(bad), isNull, reason: '$bad');
      }
    });

    test('apply and reset', () {
      LoanRules.apply(
          thresholds: const LoanThresholds(watch: 0.1, high: 0.2, bnplCount: 2),
          providers: [const LoanProvider('Only', true, 4)]);
      expect(LoanRules.thresholds.bnplCount, 2);
      expect(isBnplProvider('Only'), isTrue);
      expect(isBnplProvider('Atome'), isFalse);
      LoanRules.reset();
      expect(isBnplProvider('Atome'), isTrue);
      expect(LoanRules.thresholds.bnplCount, 3);
    });
  });

  group('RemoteConfig.fromJson', () {
    test('reads a full response', () {
      final c = RemoteConfig.fromJson({
        'ok': true,
        'ai_enabled': false,
        'ai_reason': 'switched_off',
        'ai_models': ['m1', 'm2', '', 5],
        'loan_thresholds': {'watch': 0.25, 'high': 0.4, 'bnpl_count': 4},
        'loan_providers': [
          {'name': 'Atome', 'bnpl': true, 'installments': 3}
        ],
        'announcements': [
          {'id': 1, 'title': 'a', 'message': 'b', 'level': 'info'},
          {'id': 2, 'title': '', 'message': 'broken'},
          {'id': 3, 'title': 'c', 'message': 'd', 'level': 'success'},
        ],
      });
      expect(c.fetched, isTrue);
      expect(c.aiEnabled, isFalse);
      expect(c.aiReason, 'switched_off');
      expect(c.aiModels, ['m1', 'm2']);
      expect(c.thresholds!.high, 0.4);
      expect(c.providers!.single.name, 'Atome');
      expect(c.announcements.map((a) => a.id), [1, 3], reason: 'the broken one is dropped');
    });

    test('an empty response keeps safe defaults', () {
      final c = RemoteConfig.fromJson({});
      expect(c.fetched, isTrue);
      expect(c.aiEnabled, isTrue, reason: 'unknown means allowed');
      expect(c.thresholds, isNull);
      expect(c.providers, isNull);
      expect(c.aiModels, isEmpty);
      expect(c.announcements, isEmpty);
    });

    test('wrong types never throw', () {
      final c = RemoteConfig.fromJson({
        'ai_enabled': 'yes',
        'ai_models': 'm1',
        'loan_thresholds': [1, 2],
        'loan_providers': {'a': 1},
        'announcements': 'none',
      });
      expect(c.aiEnabled, isTrue);
      expect(c.thresholds, isNull);
      expect(c.providers, isNull);
      expect(c.announcements, isEmpty);
    });

    test('shows at most 3 announcements', () {
      final c = RemoteConfig.fromJson({
        'announcements': List.generate(
            6, (i) => {'id': i + 1, 'title': 't$i', 'message': 'm$i'}),
      });
      expect(c.announcements.length, 3);
    });

    test('survives being saved and read back', () {
      final original = RemoteConfig.fromJson({
        'ai_enabled': true,
        'ai_models': ['a'],
        'loan_thresholds': {'watch': 0.3, 'high': 0.5, 'bnpl_count': 5},
        'loan_providers': [
          {'name': 'X', 'bnpl': false, 'installments': 12}
        ],
        'announcements': [
          {'id': 9, 'title': 't', 'message': 'm', 'level': 'warning'}
        ],
      });
      final back = RemoteConfig.fromJson(original.toJson());
      expect(back.aiModels, ['a']);
      expect(back.thresholds!.watch, 0.3);
      expect(back.providers!.single.defaultInstallments, 12);
      expect(back.announcements.single.level, AnnouncementLevel.warning);
    });
  });

  group('server loan settings change the warnings', () {
    LoanOverview overview() => LoanOverview.of([
          Loan(
              name: 'x',
              provider: 'Atome',
              installmentAmount: 600,
              totalInstallments: 6,
              nextDueDate: DateTime(2030, 1, 1),
              dueDay: 1),
        ], DateTime(2029, 12, 1));

    test('with the defaults 30% is a watch', () {
      final w = overview().warnings(2000); // 600 / 2000 = 30%
      expect(w.single.level, WarningLevel.watch);
    });

    test('a stricter server rule turns it into a high warning', () {
      LoanRules.apply(
          thresholds: const LoanThresholds(watch: 0.1, high: 0.25, bnplCount: 3));
      expect(overview().warnings(2000).single.level, WarningLevel.high);
    });

    test('a looser rule removes the warning', () {
      LoanRules.apply(
          thresholds: const LoanThresholds(watch: 0.4, high: 0.6, bnplCount: 3));
      expect(overview().warnings(2000), isEmpty);
    });

    test('the BNPL count comes from the settings too', () {
      LoanRules.apply(
          thresholds: const LoanThresholds(watch: 0.5, high: 0.9, bnplCount: 1));
      expect(overview().warnings(100000).any((w) => w.message.contains('BNPL')), isTrue);
    });

    test('an explicit argument wins over the global setting', () {
      LoanRules.apply(thresholds: const LoanThresholds(watch: 0.5, high: 0.9, bnplCount: 9));
      final w = overview().warnings(2000,
          thresholds: const LoanThresholds(watch: 0.1, high: 0.25, bnplCount: 3));
      expect(w.single.level, WarningLevel.high);
    });
  });
}
