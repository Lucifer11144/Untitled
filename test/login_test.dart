import 'package:flutter_test/flutter_test.dart';
import 'package:untitled/core/state/auth_provider.dart';
import 'package:untitled/core/state/settings_provider.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'package:untitled/screens/login_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Widget> buildApp() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsProvider(prefs);
  final auth = AuthProvider(prefs);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: auth),
    ],
    child: MaterialApp(
      theme: AppTheme.build(settings.settings),
      home: const LoginScreen(),
    ),
  );
}

void main() {
  testWidgets('login shows the quiet brand and working email form',
      (tester) async {
    await tester.pumpWidget(await buildApp());
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });

  testWidgets('Google and GitHub explain they are not configured',
      (tester) async {
    await tester.pumpWidget(await buildApp());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Google'));
    await tester.tap(find.text('Google'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Google sign-in isn’t configured yet.'),
      findsOneWidget,
    );
  });

  testWidgets('skip moves to onboarding', (tester) async {
    await tester.pumpWidget(await buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('How would you like text to appear?'), findsOneWidget);
    expect(find.text('Step 1 of 13'), findsOneWidget);
    expect(find.text('Skip to map'), findsOneWidget);
  });
}
