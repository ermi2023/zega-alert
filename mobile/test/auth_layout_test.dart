import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zega_alert_mobile/main.dart';
import 'package:zega_alert_mobile/l10n/app_localizations.dart';
import 'package:zega_alert_mobile/l10n/fallback_localizations.dart';
import 'package:zega_alert_mobile/screens/login_screen.dart';
import 'package:zega_alert_mobile/screens/register_screen.dart';
import 'package:zega_alert_mobile/screens/forgot_password_screen.dart';
import 'package:zega_alert_mobile/widgets/auth_widgets.dart';

Widget makeTestApp({required Widget home}) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      FallbackMaterialLocalizationsDelegate(),
      GlobalWidgetsLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
}

void main() {
  // Test 1: Check navigation from LoginScreen to RegisterScreen works in isolation
  testWidgets('login navigate to register works in simple test app', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Use makeTestApp which is a simple MaterialApp without navigatorKey
    await tester.pumpWidget(makeTestApp(home: const LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);

    // Find the "Create Account" button (it's in ZegaAuthNavigation inside a SingleChildScrollView)
    final finder = find.widgetWithText(ZegaTextButton, 'Create Account');
    expect(finder, findsOneWidget);

    // Scroll to make the button visible
    await tester.dragUntilVisible(
      finder,
      find.byType(SingleChildScrollView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();

    // Tap it
    await tester.tap(finder);
    await tester.pumpAndSettle();

    // Should now be on RegisterScreen
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Test 2: Test with ZegaAlertApp (with navigatorKey) for different sizes
  final sizes = <List<int>>[
    [320, 568],
    [360, 640],
    [390, 844],
    [412, 915],
    [768, 1024],
  ];
  for (final s in sizes) {
    for (final register in [false, true]) {
      testWidgets('login ${s[0]}x${s[1]} register=$register has no overflow', (
        tester,
      ) async {
        tester.view.physicalSize = Size(s[0].toDouble(), s[1].toDouble());
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(const ZegaAlertApp(onboardingDone: true));
        await tester.pump();

        expect(find.byType(LoginScreen), findsOneWidget);
        if (register) {
          // Tap the "Create Account" text button inside ZegaAuthNavigation
          // ZegaAuthNavigation wraps a ZegaTextButton, so find the button
          final finder = find.widgetWithText(ZegaTextButton, 'Create Account');

          // Use ensureVisible to bring the button into view
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();

          // Now tap it
          await tester.tap(finder, warnIfMissed: false);
          await tester.pumpAndSettle();

          // Should now be on RegisterScreen
          expect(find.byType(RegisterScreen), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('registration fits a compact phone screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(makeTestApp(home: const RegisterScreen()));
    await tester.pumpAndSettle();

    // Find the Create Account button specifically in the primary button
    final finder = find.byWidgetPredicate(
      (widget) =>
          widget is ZegaPrimaryButton && widget.label == 'Create Account',
    );
    expect(finder, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid login submission displays field errors', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(makeTestApp(home: const LoginScreen()));
    await tester.pumpAndSettle();

    final button = find.byType(ZegaPrimaryButton).first;
    await tester.ensureVisible(button);
    final filledButton = find.descendant(
      of: button,
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(filledButton).onPressed, isNotNull);

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<InputDecorator>(find.byType(InputDecorator))
          .any((decorator) => decorator.decoration.errorText != null),
      isTrue,
    );
  });

  testWidgets('invalid registration submission displays field errors', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(makeTestApp(home: const RegisterScreen()));
    await tester.pumpAndSettle();

    final button = find.byType(ZegaPrimaryButton).first;
    await tester.ensureVisible(button);
    final filledButton = find.descendant(
      of: button,
      matching: find.byType(FilledButton),
    );
    expect(tester.widget<FilledButton>(filledButton).onPressed, isNotNull);

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<InputDecorator>(find.byType(InputDecorator))
          .any((decorator) => decorator.decoration.errorText != null),
      isTrue,
    );
  });

  testWidgets('auth fields stay borderless until focused', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final controller = TextEditingController();
    final identifierController = TextEditingController();
    final passwordController = TextEditingController();
    addTearDown(controller.dispose);
    addTearDown(identifierController.dispose);
    addTearDown(passwordController.dispose);
    await tester.pumpWidget(
      makeTestApp(
        home: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ZegaTextField(
                controller: identifierController,
                label: 'Phone or email',
              ),
              ZegaPasswordField(
                controller: passwordController,
                label: 'Password',
              ),
              ZegaPhoneField(
                controller: controller,
                defaultCountryCode: '+251',
                countryCodes: const ['+251'],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    void expectCompactOutlinedField(Finder field) {
      final decorator = tester.widget<InputDecorator>(
        find.descendant(of: field, matching: find.byType(InputDecorator)),
      );
      expect(decorator.decoration.border, InputBorder.none);
      expect(decorator.decoration.enabledBorder, InputBorder.none);
      expect(decorator.decoration.focusedBorder, isA<OutlineInputBorder>());
      expect(decorator.decoration.isDense, isTrue);
      expect(
        decorator.decoration.contentPadding,
        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      );
    }

    expectCompactOutlinedField(find.byType(ZegaTextField));
    expectCompactOutlinedField(find.byType(ZegaPasswordField));
    expectCompactOutlinedField(find.byType(ZegaPhoneField));

    final phoneField = find.byType(ZegaPhoneField);
    final textField = tester.widget<TextField>(
      find.descendant(of: phoneField, matching: find.byType(TextField)),
    );
    expect(find.text('+251'), findsOneWidget);
    expect(
      textField.inputFormatters,
      contains(isA<LengthLimitingTextInputFormatter>()),
    );

    await tester.tap(
      find.descendant(of: phoneField, matching: find.byType(TextField)),
    );
    await tester.pump();
    final phoneDecorator = tester.widget<InputDecorator>(
      find.descendant(of: phoneField, matching: find.byType(InputDecorator)),
    );
    final identifierDecorator = tester.widget<InputDecorator>(
      find.descendant(
        of: find.byType(ZegaTextField),
        matching: find.byType(InputDecorator),
      ),
    );
    expect(phoneDecorator.isFocused, isTrue);
    expect(identifierDecorator.isFocused, isFalse);
  });

  testWidgets('login phone rejects zero and unsupported prefixes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(makeTestApp(home: const LoginScreen()));
    await tester.pumpAndSettle();

    final identifier = tester.widget<ZegaTextField>(
      find.byType(ZegaTextField).first,
    );
    final validate = identifier.validator!;
    expect(validate('0911234567'), isNotNull);
    expect(validate('+251 8 123 456 78'), isNotNull);
    expect(validate('+251 7 123 456 78'), isNull);
    expect(validate('+251 9 123 456 78'), isNull);
  });

  testWidgets('password recovery fits a compact phone screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(makeTestApp(home: const ForgotPasswordScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Forgot password?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('password recovery defaults to phone and can switch to email', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      makeTestApp(home: const ForgotPasswordScreen(initialPhone: '0911234567')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Use email instead'), findsOneWidget);
    expect(find.text('911 234 567'), findsOneWidget);

    await tester.tap(find.text('Use email instead'));
    await tester.pumpAndSettle();

    expect(find.text('Use phone instead'), findsOneWidget);
    expect(find.text('you@example.com'), findsOneWidget);
  });
}
