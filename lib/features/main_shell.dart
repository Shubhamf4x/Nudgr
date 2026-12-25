import 'package:flutter/foundation.dart' show kDebugMode;

import 'dart:async';

import 'package:provider/provider.dart';

import '../core/services/sync_service.dart';
import 'tasks/tasks_provider.dart';
import '../core/services/database_service.dart';
import 'auth/auth_provider.dart';
import 'home/home_provider.dart';
import 'notes/notes_provider.dart';
import 'focus/focus_provider.dart';
import 'steps/steps_provider.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/services/notification_service.dart';
import 'home/home_screen.dart';
import 'tasks/tasks_screen.dart';
import 'steps/steps_screen.dart';
import 'profile/profile_screen.dart';
import '../shared/widgets/floating_pill_nav_bar.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        NotificationService.refreshUpcoming().catchError((Object e) {
          if (kDebugMode) debugPrint('Task notification refresh failed');
        }),
      );
    }
  }

  StreamSubscription<void>? _restore;
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _restore?.cancel();
    super.dispose();
  }

  int _currentIndex = 0;
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore = SyncService.getInstance().restored.listen((_) {
      if (!mounted) return;
      unawaited(
        NotificationService.getInstance()
            .restoreAlerts(DatabaseService.getInstance().getTasks())
            .catchError((Object e) {
              if (kDebugMode) debugPrint('Reminder restore failed: $e');
            }),
      );
      final auth = context.read<AuthProvider>()..reloadUser();
      final home = context.read<HomeProvider>();
      home.loadData(auth.user?.displayName ?? home.state.userName);
      context.read<TasksProvider>().loadData();
      context.read<NotesProvider>().loadData();
      context.read<FocusProvider>().loadData();
      context.read<StepsProvider>().initialize();
    });
    _screens = [
      HomeScreen(
        key: const PageStorageKey('home'),
        onTasks: () {
          context.read<TasksProvider>().updateFilter(
            clearCategory: true,
            clearPriority: true,
            showCompleted: true,
            searchQuery: '',
          );
          setState(() => _currentIndex = 1);
        },
      ),
      const TasksScreen(key: PageStorageKey('tasks')),
      const SizedBox.shrink(),
      const StepsScreen(key: PageStorageKey('steps')),
      const ProfileScreen(key: PageStorageKey('profile')),
    ];

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      NotificationService.requestPermissionOnce(context);
    });
  }

  Widget _buildScreen(int index) {
    return _screens[index];
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (Platform.isAndroid) {
            SystemNavigator.pop();
          }
        },
        child: Scaffold(
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(opacity: animation, child: child);
            },
            child: _buildScreen(_currentIndex),
          ),
          bottomNavigationBar: FloatingPillNavBar(
            currentIndex: _currentIndex,
            onTap: (index) {
              if (index != 2) {
                HapticFeedback.selectionClick();
                setState(() => _currentIndex = index);
              }
            },
          ),
        ),
      ),
    );
  }
}
