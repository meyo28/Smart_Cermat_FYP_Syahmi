import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartfinance/theme/app_theme.dart';
import 'package:smartfinance/theme/theme_controller.dart';

/// Contrast ratio between two colours (WCAG): 1 = identical, 21 = black/white.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Tests pass a plain text theme so no fonts are loaded or downloaded.
ThemeData testTheme() => buildAppTheme(textTheme: ThemeData.dark().textTheme);

/// Every look and accent the user can pick.
final combos = [
  for (final t in ThemeId.values)
    for (final a in AccentId.values) (t, a),
];

void main() {
  final defaultPalette = AppPalette.of(ThemeId.midnight, AccentId.teal);
  // These tests switch the global colours; put them back for other tests.
  tearDown(() => AppColors.use(defaultPalette));

  group('readable colours in every look and accent (WCAG)', () {
    test('every combination passes', () {
      final problems = <String>[];

      void need(String name, Color fg, Color bg, double min) {
        final c = contrast(fg, bg);
        if (c < min) {
          problems.add('$name: ${c.toStringAsFixed(2)} < $min');
        }
      }

      for (final (t, a) in combos) {
        final p = AppPalette.of(t, a);
        final id = '${t.name}/${a.name}';
        final surfaces = {
          'bg': p.bg,
          'surface': p.surface,
          'surfaceHigh': p.surfaceHigh,
          'surfaceTop': p.surfaceTop,
        };

        for (final s in surfaces.entries) {
          need('$id text on ${s.key}', p.text, s.value, 4.5);
          need('$id muted on ${s.key}', p.textMuted, s.value, 4.5);
        }
        // Accent used as text/icons on cards, inputs and chips.
        need('$id accent on surface', p.accent, p.surface, 4.5);
        need('$id accent on surfaceHigh', p.accent, p.surfaceHigh, 4.0);
        need('$id accent on bg', p.accent, p.bg, 4.5);
        // Dark/light text on accent fills (buttons, chips, FAB, + button).
        need('$id onAccent on accent', p.onAccent, p.accent, 4.5);
        need('$id onAccent on accent2', p.onAccent, p.accent2, 3.0);
        // Meaning colours as text and on chips.
        for (final m in {
          'success': p.success,
          'danger': p.danger,
          'warning': p.warning,
        }.entries) {
          need('$id ${m.key} on surface', m.value, p.surface, 4.5);
          need('$id ${m.key} on surfaceHigh', m.value, p.surfaceHigh, 4.0);
          need('$id onAccent on ${m.key}', p.onAccent, m.value, 4.5);
        }
        // Placeholders and hints may be a little softer.
        need('$id faint on surfaceHigh', p.textFaint, p.surfaceHigh, 3.0);
        need('$id accent2 on surface', p.accent2, p.surface, 3.0);
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    test('hero cards stay dark enough for white text in every combination', () {
      final problems = <String>[];
      for (final (t, a) in combos) {
        AppColors.use(AppPalette.of(t, a));
        for (final stop in AppColors.hero.colors) {
          final c = contrast(Colors.white, stop);
          if (c < 4.5) {
            problems.add('${t.name}/${a.name}: white on hero $stop = '
                '${c.toStringAsFixed(2)}');
          }
        }
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  });

  group('palettes', () {
    test('dark looks are dark and the light look is light', () {
      expect(AppPalette.of(ThemeId.neon, AccentId.teal).dark, isTrue);
      expect(AppPalette.of(ThemeId.midnight, AccentId.teal).dark, isTrue);
      expect(AppPalette.of(ThemeId.light, AccentId.teal).dark, isFalse);
    });

    test('Midnight is lighter than Neon Dark', () {
      final neon = AppPalette.of(ThemeId.neon, AccentId.teal);
      final mid = AppPalette.of(ThemeId.midnight, AccentId.teal);
      expect(mid.bg.computeLuminance(), greaterThan(neon.bg.computeLuminance()));
      expect(mid.surface.computeLuminance(),
          greaterThan(neon.surface.computeLuminance()));
    });

    test('surfaces step up in lightness on dark looks', () {
      for (final t in [ThemeId.neon, ThemeId.midnight]) {
        final p = AppPalette.of(t, AccentId.teal);
        final l = [p.bg, p.surface, p.surfaceHigh, p.surfaceTop]
            .map((c) => c.computeLuminance())
            .toList();
        expect(l, orderedEquals([...l]..sort()), reason: '${t.name} order');
      }
    });

    test('each accent changes the accent colour', () {
      final seen = {
        for (final a in AccentId.values)
          AppPalette.of(ThemeId.midnight, a).accent
      };
      expect(seen.length, AccentId.values.length);
    });

    test('light look uses the deeper accent so it is readable on white', () {
      final dark = AppPalette.of(ThemeId.midnight, AccentId.teal).accent;
      final light = AppPalette.of(ThemeId.light, AccentId.teal).accent;
      expect(light.computeLuminance(), lessThan(dark.computeLuminance()));
    });
  });

  group('AppColors follows the chosen palette', () {
    test('use() switches every name', () {
      AppColors.use(AppPalette.of(ThemeId.light, AccentId.purple));
      final p = AppPalette.of(ThemeId.light, AccentId.purple);
      expect(AppColors.bg, p.bg);
      expect(AppColors.accent, p.accent);
      expect(AppColors.text, p.text);
      expect(AppColors.isDark, isFalse);
    });
  });

  group('theme wiring', () {
    test('builds a dark Material 3 theme for dark looks', () {
      AppColors.use(AppPalette.of(ThemeId.neon, AccentId.teal));
      final theme = testTheme();
      expect(theme.brightness, Brightness.dark);
      expect(theme.useMaterial3, isTrue);
      expect(theme.colorScheme.primary, AppColors.accent);
      expect(theme.colorScheme.onPrimary, AppColors.onAccent);
      expect(theme.scaffoldBackgroundColor, AppColors.bg);
    });

    test('builds a light theme for the light look', () {
      AppColors.use(AppPalette.of(ThemeId.light, AccentId.blue));
      final theme =
          buildAppTheme(textTheme: ThemeData.light().textTheme);
      expect(theme.brightness, Brightness.light);
      expect(theme.scaffoldBackgroundColor, AppColors.bg);
      expect(theme.colorScheme.primary, AppColors.accent);
    });

    test('tonal buttons keep a different fill from their text in every look',
        () {
      for (final (t, a) in combos) {
        AppColors.use(AppPalette.of(t, a));
        final scheme = testTheme().colorScheme;
        expect(scheme.secondaryContainer, isNot(scheme.onSecondaryContainer));
        expect(
            contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
            greaterThan(4.0),
            reason: '${t.name}/${a.name} tonal button');
      }
      // The shared filled-button theme must not force a fill colour when the
      // button is enabled (only the disabled look is set).
      expect(testTheme().filledButtonTheme.style?.backgroundColor?.resolve({}),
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
    final scheme = testTheme().colorScheme;
    expect(scheme.secondaryContainer, isNot(AppColors.accent));
    expect(find.text('Mark paid'), findsOneWidget);
  });

  testWidgets('a plain filled button is onAccent text on the accent',
      (tester) async {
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

  group('ThemeController', () {
    final c = ThemeController.instance;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await c.load();
    });
    tearDown(() async {
      // Back to the default so other tests are unaffected.
      await c.select(theme: ThemeId.midnight, accent: AccentId.teal);
    });

    test('defaults to Midnight with the teal accent', () {
      expect(c.theme, ThemeId.midnight);
      expect(c.accent, AccentId.teal);
      expect(AppColors.bg, AppPalette.of(ThemeId.midnight, AccentId.teal).bg);
    });

    test('select() applies the colours right away', () async {
      await c.select(theme: ThemeId.light, accent: AccentId.orange);
      expect(c.theme, ThemeId.light);
      expect(AppColors.isDark, isFalse);
      expect(AppColors.accent, AppPalette.of(ThemeId.light, AccentId.orange).accent);
    });

    test('changing only the accent keeps the look, and vice versa', () async {
      await c.select(theme: ThemeId.neon);
      await c.select(accent: AccentId.pink);
      expect(c.theme, ThemeId.neon);
      expect(c.accent, AccentId.pink);
      await c.select(theme: ThemeId.light);
      expect(c.accent, AccentId.pink);
    });

    test('notifies listeners only when something changed', () async {
      var calls = 0;
      void listener() => calls++;
      c.addListener(listener);
      await c.select(theme: ThemeId.neon);
      expect(calls, 1);
      await c.select(theme: ThemeId.neon); // same again: nothing to do
      expect(calls, 1);
      c.removeListener(listener);
    });

    test('the choice is remembered across a restart', () async {
      await c.select(theme: ThemeId.light, accent: AccentId.green);
      // A restart: the saved values are read again.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('appearance_theme'), 'light');
      expect(prefs.getString('appearance_accent'), 'green');

      await c.select(theme: ThemeId.neon, accent: AccentId.teal); // change away
      SharedPreferences.setMockInitialValues(
          {'appearance_theme': 'light', 'appearance_accent': 'green'});
      await c.load();
      expect(c.theme, ThemeId.light);
      expect(c.accent, AccentId.green);
      expect(AppColors.accent, AppPalette.of(ThemeId.light, AccentId.green).accent);
    });

    test('unknown or damaged saved values fall back safely', () async {
      SharedPreferences.setMockInitialValues(
          {'appearance_theme': 'hot-pink', 'appearance_accent': ''});
      await c.load();
      expect(c.theme, ThemeId.midnight);
      expect(c.accent, AccentId.teal);
    });
  });
}
