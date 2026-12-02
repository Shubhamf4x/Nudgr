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
  testWidgets(
    'login and registration always render light Calm even under a Dark app',
    (tester) async {
      for (final screen in [const LoginScreen(), const RegisterScreen()]) {
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.darkTheme, home: screen),
        );
        final theme = Theme.of(tester.element(find.byType(Scaffold)));
        expect(theme.brightness, Brightness.light);
        expect(theme.scaffoldBackgroundColor, AppTheme.ivory);
        expect(theme.colorScheme.primary, AppTheme.sage);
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
        expect(ThemeProvider(prefs, 'new').themeType, AppThemeType.calm);
        expect(
          provider.themeType,
          index >= 1 && index <= 6 ? AppThemeType.dark : AppThemeType.calm,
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
    'fresh install opens in Calm and the chosen theme survives restart',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final provider = ThemeProvider(prefs, 'first');
      expect(provider.themeType, AppThemeType.calm);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: Consumer<ThemeProvider>(
            builder: (_, p, _) =>
                MaterialApp(theme: p.theme, home: const AppearanceScreen()),
          ),
        ),
      );
      expect(find.text('Calm'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);
      expect(AppThemeType.values.length, 4);
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Appearance'))).brightness,
        Brightness.dark,
      );
      final restored = ThemeProvider(prefs, 'first');
      expect(ThemeProvider(prefs, null).themeType, AppThemeType.calm);
      expect(ThemeProvider(prefs, 'second').themeType, AppThemeType.calm);
      expect(restored.themeType, AppThemeType.dark);
      for (final pastel in [AppThemeType.lime, AppThemeType.peach]) {
        await tester.scrollUntilVisible(find.text(pastel.label), 160);
        await tester.tap(find.text(pastel.label));
        await tester.pumpAndSettle();
        expect(
          provider.theme.scaffoldBackgroundColor,
          pastel.theme.scaffoldBackgroundColor,
        );
        expect(provider.theme.colorScheme.onSurface, const Color(0xff161616));
        expect(ThemeProvider(prefs, 'first').themeType, pastel);
      }
      await tester.scrollUntilVisible(find.text('Calm').hitTestable(), -160);
      await tester.tap(find.text('Calm'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Appearance'))).brightness,
        Brightness.light,
      );
      expect(provider.themeType, AppThemeType.calm);
    },
  );
}
