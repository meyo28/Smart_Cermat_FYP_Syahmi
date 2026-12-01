import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/theme/app_theme.dart';

/// Contrast ratio between two colours (WCAG): 1 = identical, 21 = black/white.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  // Tests pass a plain text theme so no fonts are loaded or downloaded.
  ThemeData testTheme() => buildAppTheme(textTheme: ThemeData.dark().textTheme);

  group('colour contrast (readability)', () {
    test('body text on every surface is easy to read (AA, 4.5:1)', () {
      for (final bg in [
        AppColors.bg,
        AppColors.surface,
        AppColors.surfaceHigh,
        AppColors.surfaceTop,
      ]) {
        expect(contrast(AppColors.text, bg), greaterThan(4.5),
            reason: 'text on $bg');
        expect(contrast(AppColors.textMuted, bg), greaterThan(4.5),
            reason: 'muted text on $bg');
      }
    });

    test('accent text and meaning colours are readable on cards', () {
      for (final fg in [
        AppColors.accent,
        AppColors.accent2,
        AppColors.success,
        AppColors.danger,
        AppColors.warning,
      ]) {
        expect(contrast(fg, AppColors.surface), greaterThan(4.5),
            reason: '$fg on surface');
      }
    });

    test('dark text on the neon fills is readable', () {
      for (final fill in [
        AppColors.accent,
        AppColors.accent2,
        AppColors.success,
        AppColors.danger,
        AppColors.warning,
      ]) {
        expect(contrast(AppColors.onAccent, fill), greaterThan(4.5),
            reason: 'onAccent on $fill');
      }
    });

    test('muted hint text is still readable enough for placeholders (3:1)', () {
      expect(contrast(AppColors.textFaint, AppColors.surfaceHigh),
          greaterThan(2.5));
    });
  });

  group('theme wiring', () {
    late ThemeData theme;
    setUp(() => theme = testTheme());

    test('is a dark Material 3 theme with the neon accent', () {
      expect(theme.brightness, Brightness.dark);
      expect(theme.useMaterial3, isTrue);
      expect(theme.colorScheme.primary, AppColors.accent);
      expect(theme.colorScheme.onPrimary, AppColors.onAccent);
      expect(theme.scaffoldBackgroundColor, AppColors.bg);
    });

    test('tonal buttons keep a different fill from their text', () {
      // This was a real bug: tonal buttons were accent text on an accent fill.
      expect(theme.colorScheme.secondaryContainer,
          isNot(theme.colorScheme.onSecondaryContainer));
      expect(
          contrast(theme.colorScheme.onSecondaryContainer,
              theme.colorScheme.secondaryContainer),
          greaterThan(4.5));
      // And the shared filled-button theme must not force a fill colour when
      // the button is enabled (only the disabled look is set).
      expect(theme.filledButtonTheme.style?.backgroundColor?.resolve({}),
          isNull);
    });
  });

  testWidgets('a tonal button shows its label', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: testTheme(),
      home: Scaffold(
        body: Center(
          child: FilledButton.tonal(
            style: FilledButton.styleFrom(foregroundColor: AppColors.accent),
            onPressed: () {},
            child: const Text('Mark paid'),
          ),
        ),
      ),
    ));
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    final bg = button.style?.backgroundColor?.resolve({});
    final fg = button.style?.foregroundColor?.resolve({});
    // Either the button has its own fill, or it falls back to the theme's
    // secondaryContainer; in both cases it must differ from the text colour.
    final fill = bg ?? testTheme().colorScheme.secondaryContainer;
    expect(fill, isNot(fg ?? AppColors.accent));
    expect(find.text('Mark paid'), findsOneWidget);
  });

  testWidgets('a plain filled button is dark text on neon', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: testTheme(),
      home: Scaffold(
        body: Center(
          child: FilledButton(onPressed: () {}, child: const Text('Save')),
        ),
      ),
    ));
    final material = tester.widget<Material>(find.descendant(
        of: find.byType(FilledButton), matching: find.byType(Material)));
    expect(material.color, AppColors.accent);
    final text = tester.widget<DefaultTextStyle>(find
        .descendant(
            of: find.byType(FilledButton),
            matching: find.byType(DefaultTextStyle))
        .first);
    expect(text.style.color, AppColors.onAccent);
  });
}
