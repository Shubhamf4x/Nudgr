import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:provider/provider.dart';

import 'shared/providers/theme_provider.dart';
import 'core/theme/app_text_styles.dart';
import 'core/theme/glass.dart';
import 'core/theme/app_theme.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'shared/providers/sync_provider.dart';
import 'core/services/database_service.dart';
import 'core/services/private_preferences.dart';
import 'core/services/steps_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/sync_service.dart';
import 'features/auth/auth_provider.dart';
import 'features/billing/play_access.dart';
import 'features/billing/plan_screen.dart';
import 'features/home/home_provider.dart';
import 'features/tasks/tasks_provider.dart';
import 'features/notes/notes_provider.dart';
import 'features/calendar/calendar_provider.dart';
import 'features/focus/focus_provider.dart';
import 'features/steps/steps_provider.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/onboarding_screen.dart';
import 'features/main_shell.dart';
import 'shared/widgets/launch_splash.dart';

void main() {
  FlutterError.onError = (details) {
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (kDebugMode) debugPrint('Uncaught platform error: $error\n$stack');
    return true;
  };

  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NudgrApp());
}

class NudgrApp extends StatefulWidget {
  const NudgrApp({super.key});

  @override
  State<NudgrApp> createState() => _NudgrAppState();
}

class _NudgrAppState extends State<NudgrApp> {
  AuthProvider? _authProvider;
  late SharedPreferences _preferences;
  bool _startupFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    AuthProvider? provider;
    try {
      PrivatePreferences.install();
      await Firebase.initializeApp();

      try {
        await FirebaseAppCheck.instance.activate(
          appleProvider: kDebugMode
              ? AppleProvider.debug
              : AppleProvider.deviceCheck,
          androidProvider: kDebugMode
              ? AndroidProvider.debug
              : AndroidProvider.playIntegrity,
        );
        await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);
      } catch (_) {
        if (kDebugMode) debugPrint('App Check unavailable');
      }

      final database = DatabaseService.getInstance();
      await database.initialize();
      _preferences = database.prefs;
      await ThemeProvider.initialize(_preferences, database.getDataOwnerUid());
      await Future.wait([
        StepsService.getInstance().initialize(),
        NotificationService.getInstance().initialize(),
        SyncService.getInstance().initialize(),
      ]);

      provider = AuthProvider();
      await provider.initialize();
    } catch (e) {
      if (kDebugMode) debugPrint('Startup bootstrap failed: $e');
      provider = null;
    }

    if (!mounted) return;
    setState(() {
      _authProvider = provider;
      _startupFailed = provider == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = _authProvider;

    if (authProvider == null) {
      return MaterialApp(
        builder: AppTextStyles.scaleText,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: _startupFailed
            ? Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Nudgr could not finish starting.'),
                      TextButton(
                        onPressed: () {
                          if (!_startupFailed) return;
                          setState(() => _startupFailed = false);
                          unawaited(_bootstrap());
                        },
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            : const LaunchSplash(),
      );
    }

    return ListenableBuilder(
      listenable: authProvider,
      builder: (context, _) => MultiProvider(
        key: ValueKey(
          authProvider.isAuthenticated ? authProvider.user?.id : null,
        ),
        providers: [
          ChangeNotifierProvider(
            create: (_) => ThemeProvider(
              _preferences,
              authProvider.isAuthenticated ? authProvider.user?.id : null,
            ),
          ),
          ChangeNotifierProvider(create: (_) => SyncProvider()..startPolling()),
          ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
          if (playEdition && authProvider.isAuthenticated)
            ChangeNotifierProvider(
              create: (_) => PlayAccess(authProvider.user!.id, _preferences),
            ),
          ChangeNotifierProvider(create: (_) => HomeProvider()),
          ChangeNotifierProvider(create: (_) => TasksProvider()..loadData()),
          ChangeNotifierProvider(create: (_) => NotesProvider()),
          ChangeNotifierProvider(create: (_) => CalendarProvider()),
          ChangeNotifierProvider(create: (_) => FocusProvider()),
          ChangeNotifierProvider(
            lazy: !authProvider.isAuthenticated,
            create: (_) => StepsProvider()..initialize(),
          ),
        ],
        child: Consumer<ThemeProvider>(
          builder: (context, themeProvider, _) {
            return MaterialApp(
              themeAnimationDuration: Duration.zero,
              builder: (context, child) => ThemeBackdrop(
                child: AppTextStyles.scaleText(
                  context,
                  playEdition && authProvider.isAuthenticated
                      ? AccessGate(child: child!)
                      : child,
                ),
              ),
              title: 'Nudgr',
              debugShowCheckedModeBanner: false,
              theme: themeProvider.theme,
              home: const AuthGate(),
              routes: {
                '/login': (_) => const LoginScreen(),
                '/home': (_) => const MainShell(),
              },
            );
          },
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        switch (auth.state) {
          case AuthState.initial:
            return Scaffold(
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              body: const Center(
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            );
          case AuthState.authenticated:
            return auth.onboardingComplete
                ? const MainShell()
                : const OnboardingScreen();
          case AuthState.loading:
          case AuthState.unauthenticated:
          case AuthState.error:
            return const LoginScreen();
        }
      },
    );
  }
}
