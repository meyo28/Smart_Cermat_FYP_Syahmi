import 'package:flutter/material.dart';
import '../models/remote_models.dart';
import '../pages/learn_page.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';

/// Which article is "today's tip": one a day, going round the list in order.
Article? tipOfTheDay(List<Article> articles, DateTime today) {
  if (articles.isEmpty) return null;
  final days = DateTime(today.year, today.month, today.day)
      .difference(DateTime(2024, 1, 1))
      .inDays;
  return articles[days % articles.length];
}

/// A small card on Home that leads into the Learn section.
class LearnTeaser extends StatelessWidget {
  /// For tests; the app uses the shared one and today's date.
  final Cloud? cloud;
  final DateTime? today;
  const LearnTeaser({super.key, this.cloud, this.today});

  @override
  Widget build(BuildContext context) {
    final c = cloud ?? Cloud.instance;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final tip = tipOfTheDay(learnArticles(c), today ?? DateTime.now());
        if (tip == null) return const SizedBox.shrink();
        return Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ArticlePage(article: tip))),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
                    child: Icon(Icons.lightbulb_outline, color: AppColors.accent, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('Tip of the day',
                                style: TextStyle(
                                    color: AppColors.accent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700)),
                            const Spacer(),
                            GestureDetector(
                              onTap: () => Navigator.push(context,
                                  MaterialPageRoute(builder: (_) => const LearnPage())),
                              child: Text('See all',
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(tip.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                        if (tip.summary.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(tip.summary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: AppColors.textMuted, fontSize: 13, height: 1.35)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
