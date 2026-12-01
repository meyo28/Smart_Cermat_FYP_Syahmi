// Turns an article's text into blocks the app can draw. The rules are the
// same ones the admin's live preview uses:
//
//   blank line = new paragraph    "## text" = heading
//   "- text" = bullet             **text** = bold
//
// Anything else is plain text, so a mistake in an article can never break the
// screen: at worst it just looks plain.

enum BlockType { heading, paragraph, bullet }

/// A piece of text, bold or not.
class TextRun {
  final String text;
  final bool bold;
  const TextRun(this.text, {this.bold = false});

  @override
  bool operator ==(Object other) =>
      other is TextRun && other.text == text && other.bold == bold;

  @override
  int get hashCode => Object.hash(text, bold);

  @override
  String toString() => bold ? '**$text**' : text;
}

class ArticleBlock {
  final BlockType type;
  final List<TextRun> runs;
  const ArticleBlock(this.type, this.runs);

  String get plainText => runs.map((r) => r.text).join();
}

final _boldPattern = RegExp(r'\*\*(.+?)\*\*');

/// "a **b** c" -> [a , **b**,  c]. A lone "**" with no partner stays as typed.
List<TextRun> parseInline(String text) {
  final runs = <TextRun>[];
  var last = 0;
  for (final m in _boldPattern.allMatches(text)) {
    if (m.start > last) runs.add(TextRun(text.substring(last, m.start)));
    runs.add(TextRun(m.group(1)!, bold: true));
    last = m.end;
  }
  if (last < text.length) runs.add(TextRun(text.substring(last)));
  return runs;
}

List<ArticleBlock> parseArticleBody(String body) {
  final blocks = <ArticleBlock>[];
  final paragraph = <String>[];

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    blocks.add(ArticleBlock(BlockType.paragraph, parseInline(paragraph.join(' '))));
    paragraph.clear();
  }

  for (final raw in body.replaceAll('\r', '').split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      flushParagraph();
    } else if (line.startsWith('## ')) {
      flushParagraph();
      blocks.add(ArticleBlock(BlockType.heading, parseInline(line.substring(3).trim())));
    } else if (line.startsWith('- ')) {
      flushParagraph();
      blocks.add(ArticleBlock(BlockType.bullet, parseInline(line.substring(2).trim())));
    } else {
      paragraph.add(line);
    }
  }
  flushParagraph();
  return blocks;
}
