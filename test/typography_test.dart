import 'package:nudgr/core/theme/app_text_styles.dart';
import 'package:nudgr/features/tasks/tasks_provider.dart';
import 'package:nudgr/features/tasks/tasks_screen.dart';
import 'package:nudgr/features/notes/notes_screen.dart';
import 'package:nudgr/features/notes/notes_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nudgr/core/constants/app_constants.dart';
import 'package:nudgr/core/services/database_service.dart';
import 'package:nudgr/core/theme/app_theme.dart';
import 'package:nudgr/features/auth/login_screen.dart';
import 'package:nudgr/features/auth/register_screen.dart';
import 'package:nudgr/features/calendar/calendar_provider.dart';
import 'package:nudgr/features/calendar/calendar_screen.dart';
import 'package:nudgr/features/focus/focus_provider.dart';
import 'package:nudgr/features/focus/focus_screen.dart';
import 'package:nudgr/features/nutrition/nutrition_screen.dart';
import 'package:nudgr/features/settings/legal_screens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      AppConstants.fontFamily,
    )..addFont(rootBundle.load('assets/fonts/BricolageGrotesque.ttf'))).load();
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.getInstance().initialize();
  });
  for (final (width, scale, theme) in [
    (320.0, 2.0, AppTheme.lightTheme),
    (430.0, 1.0, AppTheme.darkTheme),
    (360.0, 1.3, AppTheme.blueTheme),
    (390.0, 1.0, AppTheme.purpleTheme),
    (375.0, 1.1, AppTheme.glassTheme),
  ]) {
    testWidgets('Bricolage layouts at width $width and text scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Bricolage Grotesque');
      for (final screen in <Widget>[
        const LoginScreen(),
        const RegisterScreen(),
        const NutritionScreen(),
        ChangeNotifierProvider(
          create: (_) => TasksProvider(),
          child: const TasksScreen(),
        ),
        ChangeNotifierProvider(
          create: (_) => NotesProvider(),
          child: const NotesScreen(),
        ),
        ChangeNotifierProvider(
          create: (_) => FocusProvider(),
          child: const FocusScreen(),
        ),
        ChangeNotifierProvider(
          create: (_) => CalendarProvider()..focusOnDate(DateTime(2026, 5, 1)),
          child: const CalendarScreen(),
        ),
        const PrivacyPolicyScreen(),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: Builder(
                builder: (context) => AppTextStyles.scaleText(context, child),
              ),
            ),
            home: screen,
          ),
        );
        await tester.pumpAndSettle();
        final screenContext = tester.element(find.byType(Scaffold).first);
        expect(
          MediaQuery.textScalerOf(screenContext).scale(16),
          closeTo(16 * 1.16 * scale, .001),
        );
        expect(
          tester.takeException(),
          isNull,
          reason: screen.runtimeType.toString(),
        );
      }
    });
  }
}
