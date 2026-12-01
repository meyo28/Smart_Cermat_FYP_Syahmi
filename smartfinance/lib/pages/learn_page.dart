import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/starter_articles.dart';
import '../models/article_body.dart';
import '../models/remote_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';

/// The articles to show: the server's if it has sent any, else the ones built
/// into the app. Sorted by the admin's order.
List<Article> learnArticles(Cloud cloud) {
  final list = cloud.articles.isNotEmpty ? cloud.articles : starterArticles;
  return [...list]..sort((a, b) {
      final c = a.sortOrder.compareTo(b.sortOrder);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
}

String _languageName(String code) => code == 'ms' ? 'Bahasa Malaysia' : 'English';

class LearnPage extends StatefulWidget {
  /// For tests; the app uses the shared one.
  final Cloud? cloud;
  const LearnPage({super.key, this.cloud});

  @override
  State<LearnPage> createState() => _LearnPageState();
}

class _LearnPageState extends State<LearnPage> {
  static const _prefKey = 'learn_language';

  Cloud get _cloud => widget.cloud ?? Cloud.instance;

  String _language = 'all'; // all, en, ms
  String? _category;

  @override
  void initState() {
    super.initState();
    _restoreLanguage();
  }

  Future<void> _restoreLanguage() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_prefKey);
      if (saved == 'en' || saved == 'ms' || saved == 'all') {
        if (mounted) setState(() => _language = saved!);
      }
    } catch (_) {}
  }

  Future<void> _setLanguage(String v) async {
    setState(() {
      _language = v;
      _category = null;
    });
    try {
      await (await SharedPreferences.getInstance()).setString(_prefKey, v);
    } catch (_) {}
  }

  Future<void> _refresh() async {
    if (!_cloud.enabled) return;
    final ok = await _cloud.refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Articles are up to date.'
          : "Couldn't reach the server. Showing the saved articles."),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Learn')),
      body: ListenableBuilder(
        listenable: _cloud,
        builder: (context, _) {
          final all = learnArticles(_cloud);
          final byLanguage =
              _language == 'all' ? all : all.where((a) => a.language == _language).toList();
          final categories = {for (final a in byLanguage) a.category}.toList()..sort();
          final shown = _category == null
              ? byLanguage
              : byLanguage.where((a) => a.category == _category).toList();

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Text(
                  'Short reads on money, BNPL and staying safe.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (code, label) in const [
                      ('all', 'All'),
                      ('en', 'English'),
                      ('ms', 'Bahasa Malaysia'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _language == code,
                        onSelected: (_) => _setLanguage(code),
                      ),
                  ],
                ),
                if (categories.length > 1) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final c in [null, ...categories])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(c ?? 'Every topic'),
                              selected: _category == c,
                              onSelected: (_) => setState(() => _category = c),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 50),
                    child: Column(
                      children: [
                        Icon(Icons.menu_book_outlined, size: 44, color: AppColors.textFaint),
                        const SizedBox(height: 10),
                        Text('Nothing here yet.',
                            style: TextStyle(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                for (final a in shown) _ArticleCard(article: a, cloud: _cloud),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  final Article article;
  final Cloud cloud;
  const _ArticleCard({required this.article, required this.cloud});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => ArticlePage(article: article))),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(article.category,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent)),
                ),
                const SizedBox(height: 10),
                Text(article.title,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
                if (article.summary.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(article.summary,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13.5, height: 1.4)),
                ],
                const SizedBox(height: 10),
                Text(
                  '${article.readMinutes} min read · ${_languageName(article.language)}',
                  style: TextStyle(color: AppColors.textFaint, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ArticlePage extends StatelessWidget {
  final Article article;
  const ArticlePage({super.key, required this.article});

  @override
  Widget build(BuildContext context) {
    final ms = article.language == 'ms';
    return Scaffold(
      appBar: AppBar(title: Text(article.category)),
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Text(article.title,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.25)),
            const SizedBox(height: 8),
            Text(
              '${article.readMinutes} ${ms ? 'min bacaan' : 'min read'} · ${_languageName(article.language)}',
              style: TextStyle(color: AppColors.textFaint, fontSize: 12.5),
            ),
            const SizedBox(height: 18),
            ArticleBodyView(body: article.body),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                ms
                    ? 'Maklumat umum untuk pendidikan, bukan nasihat kewangan berlesen.'
                    : 'General information for learning, not licensed financial advice.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Draws article text: headings, paragraphs, bullets and bold.
class ArticleBodyView extends StatelessWidget {
  final String body;
  const ArticleBodyView({super.key, required this.body});

  TextSpan _spans(List<TextRun> runs) => TextSpan(
        children: [
          for (final r in runs)
            TextSpan(text: r.text, style: r.bold ? const TextStyle(fontWeight: FontWeight.w700) : null),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: 15.5, height: 1.6, color: AppColors.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final b in parseArticleBody(body))
          switch (b.type) {
            BlockType.heading => Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: Text.rich(_spans(b.runs),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.3)),
              ),
            BlockType.paragraph => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text.rich(_spans(b.runs), style: base),
              ),
            BlockType.bullet => Padding(
                padding: const EdgeInsets.only(bottom: 8, left: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 10, right: 12),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                      ),
                    ),
                    Expanded(child: Text.rich(_spans(b.runs), style: base)),
                  ],
                ),
              ),
          },
      ],
    );
  }
}
