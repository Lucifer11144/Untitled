import 'package:flutter_test/flutter_test.dart';
import 'package:untitled/core/state/settings_provider.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'package:untitled/screens/appearance_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<SettingsProvider> pumpAppearance(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsProvider(prefs);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ],
        child: MaterialApp(
          theme: AppTheme.build(settings.settings),
          home: const AppearanceScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return settings;
  }

  testWidgets('shows only Mode toggle and the 4 themes in order',
      (tester) async {
    await pumpAppearance(tester);

    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    // Exact order: Hive, Bloom, Glass, Graphite.
    final labels = ['Hive', 'Bloom', 'Glass', 'Graphite'];
    final positions = <double>[];
    for (final label in labels) {
      expect(find.text(label), findsOneWidget, reason: label);
      positions.add(tester.getTopLeft(find.text(label)).dy);
    }
    // First row (Hive, Bloom) sits above the second row (Glass, Graphite).
    expect(positions[0], lessThan(positions[2]));
    expect(positions[1], lessThan(positions[3]));
    expect(
      tester.getTopLeft(find.text('Hive')).dx,
      lessThan(tester.getTopLeft(find.text('Bloom')).dx),
    );
    // Removed legacy controls must not reappear.
    expect(find.text('Reset to monochrome'), findsNothing);
    expect(find.text('Colour tokens'), findsNothing);
    expect(find.text('Preview'), findsNothing);
  });

  testWidgets('mode and theme choices persist through the provider',
      (tester) async {
    final settings = await pumpAppearance(tester);
    // Defaults on launch: Graphite Dark.
    expect(settings.settings.themeMode, 'dark');
    expect(settings.settings.themeId, 'graphite');

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(settings.settings.themeMode, 'light');

    await tester.tap(find.text('Hive'));
    await tester.pumpAndSettle();
    expect(settings.settings.themeId, 'hive');

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(settings.settings.themeMode, 'dark');
    expect(settings.settings.themeId, 'hive');

    await tester.tap(find.text('Bloom'));
    await tester.pumpAndSettle();
    expect(settings.settings.themeId, 'bloom');

    // Persisted to SharedPreferences (survives restart via decode).
    final prefs = await SharedPreferences.getInstance();
    final reloaded = SettingsProvider(prefs);
    expect(reloaded.settings.themeMode, 'dark');
    expect(reloaded.settings.themeId, 'bloom');
  });
}
