import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/main.dart';

void main() {
  testWidgets('SmartCermat app starts without errors',
      (WidgetTester tester) async {
    // Build the app and trigger a frame. RootGate shows a loading spinner
    // while it checks who is logged in (that needs real storage, which isn't
    // available in a unit test), so this is only a smoke test.
    await tester.pumpWidget(const SmartCermatApp());

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
