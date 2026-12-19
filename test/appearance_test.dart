import 'package:flutter/material.dart';
import 'package:nudgr/core/theme/app_theme.dart';
import 'package:nudgr/features/auth/login_screen.dart';
import 'package:nudgr/features/auth/register_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nudgr/features/settings/appearance_screen.dart';
import 'package:nudgr/shared/providers/theme_provider.dart';

void main() {
  test('retired presets use Light', () {
    for (final previous in ['lime', 'peach']) {
      expect(AppThemeType.fromPreference(previous), AppThemeType.light);
    }
  });
  test('previous Calm preferences open Light', () {
    expect(AppThemeType.fromPreference('calm'), AppThemeType.light);
  });

  testWidgets(
    'login and registration always render Light even under a Dark app',
    (tester) async {
      for (final screen in [const LoginScreen(), const RegisterScreen()]) {
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.darkTheme, home: screen),
        );
        final theme = Theme.of(tester.element(find.byType(Scaffold)));
        expect(theme.brightness, Brightness.light);
        expect(theme.scaffoldBackgroundColor, Colors.white);
        expect(theme.colorScheme.primary, const Color(0xff161616));
      }
    },
  );
  testWidgets('account forms fit a compact phone with larger text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final screen in [const LoginScreen(), const RegisterScreen()]) {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: screen,
        ),
      );
      await tester.ensureVisible(find.text('Continue with Google'));
      expect(tester.takeException(), isNull);
    }
  });
  test(
    'legacy dark palettes migrate and invalid preferences recover',
    () async {
      for (final index in [-1, 0, 1, 2, 3, 4, 5, 6, 7, 999]) {
        SharedPreferences.setMockInitialValues({'app_theme': index});
        final prefs = await SharedPreferences.getInstance();
        await ThemeProvider.migrate(prefs, 'returning');
        final provider = ThemeProvider(prefs, 'returning');
        expect(ThemeProvider(prefs, 'new').themeType, AppThemeType.light);
        expect(
          provider.themeType,
          index >= 1 && index <= 6 ? AppThemeType.dark : AppThemeType.light,
        );
        expect(
          (await SharedPreferences.getInstance()).containsKey('app_theme'),
          false,
        );
        provider.dispose();
      }
    },
  );
  testWidgets(
    'fresh install opens in Light and the chosen theme survives restart',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = ThemeProvider(prefs, 'first');
      expect(provider.themeType, AppThemeType.light);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: Consumer<ThemeProvider>(
            builder: (_, p, _) =>
                MaterialApp(theme: p.theme, home: const AppearanceScreen()),
          ),
        ),
      );
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);
      expect(AppThemeType.values.length, 5);
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Appearance'))).brightness,
        Brightness.dark,
      );
      final restored = ThemeProvider(prefs, 'first');
      expect(ThemeProvider(prefs, null).themeType, AppThemeType.light);
      expect(ThemeProvider(prefs, 'second').themeType, AppThemeType.light);
      expect(restored.themeType, AppThemeType.dark);
      for (final pastel in [
        AppThemeType.blue,
        AppThemeType.purple,
        AppThemeType.glass,
      ]) {
        await tester.scrollUntilVisible(find.text(pastel.label), 160);
        await tester.tap(find.text(pastel.label));
        await tester.pumpAndSettle();
        expect(
          provider.theme.scaffoldBackgroundColor,
          pastel.theme.scaffoldBackgroundColor,
        );
        expect(
          provider.theme.colorScheme.primary,
          pastel.theme.colorScheme.primary,
        );
        expect(ThemeProvider(prefs, 'first').themeType, pastel);
      }
      await tester.scrollUntilVisible(find.text('Light').hitTestable(), -160);
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Appearance'))).brightness,
        Brightness.light,
      );
      expect(provider.themeType, AppThemeType.light);
    },
  );
}
