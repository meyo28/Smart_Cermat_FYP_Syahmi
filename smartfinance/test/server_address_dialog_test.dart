import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartfinance/pages/server_address_dialog.dart';
import 'package:smartfinance/services/cloud.dart';
import 'package:smartfinance/theme/app_theme.dart';

const _built = 'http://10.0.2.2/FYP1/admin/api';
const _phone = 'http://192.168.1.20/FYP1/admin/api';

Cloud _cloud({required bool serverUp}) => Cloud(
      baseUrl: _built,
      token: 't',
      client: MockClient((req) async => serverUp && req.url.toString().startsWith(_phone)
          ? http.Response('{"ok":true}', 200)
          : http.Response('{}', 404)),
    );

Future<void> _open(WidgetTester tester, Cloud c) async {
  await tester.pumpWidget(MaterialApp(
    theme: buildAppTheme(textTheme: ThemeData.dark().textTheme),
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => showServerAddressDialog(context, cloud: c),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows the current address', (tester) async {
    await _open(tester, _cloud(serverUp: true));
    expect(find.text('Server address'), findsOneWidget);
    expect(find.text(_built), findsOneWidget);
  });

  testWidgets('Test reports success or failure without saving', (tester) async {
    final c = _cloud(serverUp: true);
    await _open(tester, c);
    await tester.enterText(find.byType(TextField), _phone);
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    expect(find.text('Connected. The server answered.'), findsOneWidget);
    expect(c.baseUrl, _built);

    await tester.enterText(find.byType(TextField), 'http://192.168.1.99/api');
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No answer'), findsOneWidget);
  });

  testWidgets('a bad address is refused', (tester) async {
    final c = _cloud(serverUp: true);
    await _open(tester, c);
    await tester.enterText(find.byType(TextField), '192.168.1.20');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('http://'), findsWidgets);
    expect(c.baseUrl, _built);
  });

  testWidgets('Save switches the address and Reset brings the built-in one back', (tester) async {
    final c = _cloud(serverUp: true);
    await _open(tester, c);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Reset')).onPressed, isNull);

    await tester.enterText(find.byType(TextField), _phone);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(c.baseUrl, _phone);
    expect(find.text('Saved. Connected.'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(c.baseUrl, _built);
    expect(find.text(_built), findsOneWidget);
  });
}
