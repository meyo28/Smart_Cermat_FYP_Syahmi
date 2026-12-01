import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/theme/app_theme.dart';
import 'package:smartfinance/widgets/app_bottom_bar.dart';

const _tabs = [
  BarItem(Icons.home_rounded, 'Home'),
  BarItem(Icons.account_balance_wallet_rounded, 'Transactions'),
  BarItem(Icons.bar_chart_rounded, 'Reports'),
  BarItem(Icons.smart_toy_rounded, 'AI'),
  BarItem(Icons.more_horiz_rounded, 'More'),
];

Widget _app({
  int current = 0,
  required ValueChanged<int> onTap,
  required VoidCallback onAdd,
}) =>
    MaterialApp(
      home: Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: AppBottomBar(
          items: _tabs,
          leftCount: 2,
          currentIndex: current,
          onTap: onTap,
          onAdd: onAdd,
        ),
      ),
    );

void main() {
  testWidgets('shows every tab label and the + button', (tester) async {
    await tester.pumpWidget(_app(onTap: (_) {}, onAdd: () {}));
    for (final t in _tabs) {
      expect(find.text(t.label), findsOneWidget);
    }
    expect(find.byIcon(Icons.add), findsOneWidget);
  });

  testWidgets('tapping a tab reports its index', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(_app(onTap: taps.add, onAdd: () {}));

    await tester.tap(find.text('Transactions'));
    await tester.tap(find.text('Reports'));
    await tester.tap(find.text('AI'));
    await tester.tap(find.text('More'));
    await tester.tap(find.text('Home'));
    expect(taps, [1, 2, 3, 4, 0]);
  });

  testWidgets('tapping + calls onAdd and does not switch tab', (tester) async {
    var adds = 0;
    final taps = <int>[];
    await tester.pumpWidget(_app(onTap: taps.add, onAdd: () => adds++));

    await tester.tap(find.byIcon(Icons.add));
    expect(adds, 1);
    expect(taps, isEmpty);
  });

  testWidgets('the + sits in the horizontal centre of the screen',
      (tester) async {
    await tester.pumpWidget(_app(onTap: (_) {}, onAdd: () {}));
    final centre = tester.getCenter(find.byIcon(Icons.add));
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(centre.dx, closeTo(screen.width / 2, 0.5));
  });

  testWidgets('the + rises above the bar', (tester) async {
    await tester.pumpWidget(_app(onTap: (_) {}, onAdd: () {}));
    final plusTop = tester.getTopLeft(find.byIcon(Icons.add)).dy;
    final labelTop = tester.getTopLeft(find.text('Home')).dy;
    expect(plusTop, lessThan(labelTop));
  });

  testWidgets('selected tab is highlighted, others are not', (tester) async {
    await tester.pumpWidget(_app(current: 2, onTap: (_) {}, onAdd: () {}));
    Color colorOf(String label) =>
        tester.widget<Text>(find.text(label)).style!.color!;

    expect(colorOf('Reports'), AppColors.accent);
    expect(colorOf('Home'), isNot(AppColors.accent));
    expect(colorOf('More'), isNot(AppColors.accent));
  });

  testWidgets('fits a small 320 dp wide phone without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(current: 2, onTap: (_) {}, onAdd: () {}));
    expect(tester.takeException(), isNull);

    // Every label must stay fully on screen and not collide with the +.
    final plus = tester.getRect(find.byIcon(Icons.add));
    for (final t in _tabs) {
      final r = tester.getRect(find.text(t.label));
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(320));
      expect(r.overlaps(plus), isFalse, reason: '${t.label} overlaps the +');
    }
  });

  testWidgets('big text size does not overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
      child: _app(onTap: (_) {}, onAdd: () {}),
    ));
    expect(tester.takeException(), isNull);
  });
}
