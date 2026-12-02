import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stroy_app/providers/language_provider.dart';
import 'package:stroy_app/main.dart';
import 'package:stroy_app/providers/auth_provider.dart';
import 'package:stroy_app/providers/theme_provider.dart';
import 'package:stroy_app/providers/cart_provider.dart';

void main() {
  testWidgets('App starts and shows Splash screen', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => CartProvider()),
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ],
        child: const StroyApp(),
      ),
    );
    await tester.pump();
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Opening Stroy AI from home keeps the camera off the chat', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    // The test font's fixed-width glyphs are wider than the app font.
    tester.platformDispatcher.textScaleFactorTestValue = 0.65;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(create: (_) => ThemeProvider()),
              ChangeNotifierProvider<AuthProvider>(
                create: (_) => _DirectorAuthProvider(),
              ),
              ChangeNotifierProvider(create: (_) => CartProvider()),
              ChangeNotifierProvider(create: (_) => LanguageProvider()),
            ],
            child: const StroyApp(),
          ),
        );
        await tester.pumpAndSettle();

        final camera = find.byTooltip('Қоймаға қабылдау');
        expect(camera.hitTestable(), findsOneWidget);
        await tester.tap(find.text('AI-мен сөйлесу'));
        await tester.pumpAndSettle();

        expect(find.text('Stroy AI'), findsOneWidget);
        expect(camera, findsNothing);
        expect(find.byTooltip('Жіберу').hitTestable(), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'Ертең жиналыс');
        await tester.tap(find.byTooltip('Жіберу'));
        await tester.pump();
        expect(
          find.descendant(
            of: find.byType(ListView),
            matching: find.text('Ертең жиналыс'),
          ),
          findsOneWidget,
        );

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(camera.hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      () => MockClient(
        (request) async => http.Response(
          request.url.path.endsWith('/workspace/voice')
              ? '{"reply":{"details":"Жиналыс нешеде?"}}'
              : '{}',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
  });
}

class _DirectorAuthProvider extends AuthProvider {
  @override
  Map<String, dynamic> get user => {
    'id': 1,
    'role': 'general_director',
    'full_name': 'Директор',
  };

  @override
  bool get isLoading => false;

  @override
  Future<void> checkAuth() async {}
}
