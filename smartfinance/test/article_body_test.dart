import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/data/starter_articles.dart';
import 'package:smartfinance/models/article_body.dart';

void main() {
  group('parseInline', () {
    test('plain text stays one run', () {
      expect(parseInline('hello world'), [const TextRun('hello world')]);
    });

    test('bold in the middle, start and end', () {
      expect(parseInline('a **b** c'),
          [const TextRun('a '), const TextRun('b', bold: true), const TextRun(' c')]);
      expect(parseInline('**b** c'), [const TextRun('b', bold: true), const TextRun(' c')]);
      expect(parseInline('a **b**'), [const TextRun('a '), const TextRun('b', bold: true)]);
    });

    test('several bold parts', () {
      expect(parseInline('**a** and **b**'), [
        const TextRun('a', bold: true),
        const TextRun(' and '),
        const TextRun('b', bold: true),
      ]);
    });

    test('a lone ** is left as typed', () {
      expect(parseInline('5 ** 2 is odd'), [const TextRun('5 ** 2 is odd')]);
      expect(parseInline('**unclosed'), [const TextRun('**unclosed')]);
    });

    test('empty gives nothing', () {
      expect(parseInline(''), isEmpty);
    });
  });

  group('parseArticleBody', () {
    test('paragraphs are split on blank lines and lines are joined', () {
      final b = parseArticleBody('one\ntwo\n\nthree');
      expect(b.length, 2);
      expect(b[0].type, BlockType.paragraph);
      expect(b[0].plainText, 'one two');
      expect(b[1].plainText, 'three');
    });

    test('headings and bullets', () {
      final b = parseArticleBody('## Title\n\n- one\n- two **bold**\n\nEnd.');
      expect(b.map((x) => x.type), [
        BlockType.heading,
        BlockType.bullet,
        BlockType.bullet,
        BlockType.paragraph,
      ]);
      expect(b[0].plainText, 'Title');
      expect(b[2].runs, [const TextRun('two '), const TextRun('bold', bold: true)]);
    });

    test('a heading or bullet ends the paragraph before it', () {
      final b = parseArticleBody('Intro line\n## Heading\n- item\nafter');
      expect(b.map((x) => x.type), [
        BlockType.paragraph,
        BlockType.heading,
        BlockType.bullet,
        BlockType.paragraph,
      ]);
    });

    test('Windows line endings and stray spaces are handled', () {
      final b = parseArticleBody('  ## Hi  \r\n\r\n  - a  \r\n  - b\r\n');
      expect(b.map((x) => x.type), [BlockType.heading, BlockType.bullet, BlockType.bullet]);
      expect(b[0].plainText, 'Hi');
      expect(b[1].plainText, 'a');
    });

    test('"##" and "-" without a space are just text', () {
      final b = parseArticleBody('##nospace\n\n-dash');
      expect(b.map((x) => x.type), [BlockType.paragraph, BlockType.paragraph]);
    });

    test('empty or blank text gives no blocks and never throws', () {
      expect(parseArticleBody(''), isEmpty);
      expect(parseArticleBody('  \n \n'), isEmpty);
    });
  });

  group('built-in starter articles', () {
    test('have unique negative ids, so they never clash with the server', () {
      final ids = starterArticles.map((a) => a.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.every((i) => i < 0), isTrue);
    });

    test('all read properly and have a title, summary and category', () {
      for (final a in starterArticles) {
        expect(a.title, isNotEmpty);
        expect(a.summary, isNotEmpty);
        expect(a.summary.length, lessThanOrEqualTo(300));
        expect(a.category, isNotEmpty);
        final blocks = parseArticleBody(a.body);
        expect(blocks.length, greaterThan(3), reason: a.title);
        expect(blocks.any((b) => b.type == BlockType.heading), isTrue);
        expect(a.readMinutes, greaterThanOrEqualTo(1));
      }
    });

    test('cover English and Bahasa Malaysia', () {
      expect(starterArticles.any((a) => a.language == 'en'), isTrue);
      expect(starterArticles.any((a) => a.language == 'ms'), isTrue);
    });
  });
}
