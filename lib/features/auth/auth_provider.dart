import 'dart:async';
import '../../core/services/notification_service.dart';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/user_model.dart';
import '../../shared/providers/theme_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/database_service.dart';
import '../../core/services/steps_service.dart';

enum AuthState { initial, loading, authenticated, unauthenticated, error }

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService.getInstance();
  final SyncService _syncService = SyncService.getInstance();
  final DatabaseService _db = DatabaseService.getInstance();
  AuthState _state = AuthState.initial;
  UserModel? _user;
  String? _error;
  bool _onboardingComplete = true;

  AuthState get state => _state;
  UserModel? get user => _user;
  String? get error => _error;
  bool get isAuthenticated => _state == AuthState.authenticated;
  bool get onboardingComplete => _onboardingComplete;

  bool get cloudSyncEnabled => _user?.isGoogleAccount ?? false;

  Future<void> initialize() async {
    _state = AuthState.loading;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      _onboardingComplete = prefs.getBool('onboarding_complete') ?? false;
    } catch (_) {}

    try {
      await _authService.initialize();
    } catch (e) {
      debugPrint('Auth init failed: $e');
    }

    _user = _authService.currentUser;

    if (_user != null) {
      try {
        await _activateSession();
      } catch (e) {
        _user = null;
        _state = AuthState.error;
        _error = 'Could not open your local data.';
        notifyListeners();
        return;
      }
      _state = AuthState.authenticated;
    } else {
      _state = AuthState.unauthenticated;
    }
    notifyListeners();
  }

  void completeRestore() {
    final original = _user;
    _authService.completeRestore().then((_) async {
      if (!identical(original, _user)) return;
      final refreshed = _authService.currentUser;
      if (refreshed == null) {
        if (_user == null && _state == AuthState.unauthenticated) {
          notifyListeners();
        }
        return;
      }
      if (_user == null || refreshed.updatedAt.isAfter(_user!.updatedAt)) {
        _user = refreshed;
        if (_state == AuthState.unauthenticated) {
          try {
            await _activateSession();
            _state = AuthState.authenticated;
          } catch (e) {
            _error = e.toString();
            _state = AuthState.error;
            _user = null;
          }
        }
        notifyListeners();
      }
    });
  }

  Future<void> _activateSession() async {
    _onboardingComplete = _db.prefs.getBool('onboarding_complete') ?? false;
    final owner = _db.getDataOwnerUid();
    final uid = _user!.id;
    await _syncService.clearUserData();
    if (owner != uid) {
      await StepsService.getInstance().stopForegroundTracking();
      StepsService.getInstance().invalidateToday();
    }
    await _db.activateOwner(uid, owner);
    final notifications = NotificationService.getInstance();
    notifications.reloadForOwner();
    await _syncService.setUser(uid, cloudEnabled: cloudSyncEnabled);
    unawaited(_restoreReminders(notifications));
  }

  Future<void> _restoreReminders(NotificationService notifications) async {
    try {
      await notifications.restoreAlerts(_db.getTasks());
    } catch (e) {
      debugPrint('Reminder restore failed: $e');
    }
  }

  Future<bool> login({required String email, required String password}) async {
    if (_state == AuthState.loading) return false;
    _state = AuthState.loading;
    _error = null;
    notifyListeners();

    try {
      _user = await _authService.login(email: email, password: password);
      await _activateSession();
      _state = AuthState.authenticated;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _state = AuthState.error;
      notifyListeners();
      return false;
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    required String displayName,
    String? username,
  }) async {
    if (_state == AuthState.loading) return false;
    _state = AuthState.loading;
    _error = null;
    notifyListeners();

    try {
      _user = await _authService.register(
        email: email,
        password: password,
        displayName: displayName,
        username: username,
      );
      await _activateSession();
      _state = AuthState.authenticated;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _state = AuthState.error;
      notifyListeners();
      return false;
    }
  }

  Future<bool> signInWithGoogle() async {
    if (_state == AuthState.loading) return false;
    _state = AuthState.loading;
    _error = null;
    notifyListeners();

    try {
      _user = await _authService.signInWithGoogle();
      await _activateSession();
      _state = AuthState.authenticated;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      _state = AuthState.unauthenticated;
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    await _syncService.clearUserData();
    try {
      await _authService.logout();
    } catch (_) {
      await _activateSession();
      rethrow;
    }
    await StepsService.getInstance().stopForegroundTracking();
    try {
      await NotificationService.getInstance().suspendAccountAlerts();
    } catch (e) {
      debugPrint('Reminder cleanup failed: $e');
    }
    _user = null;
    _state = AuthState.unauthenticated;
    notifyListeners();
  }

  Future<bool> updateProfile({
    String? displayName,
    String? username,
    String? bio,
    String? photoUrl,
  }) async {
    try {
      _user = await _authService.updateProfile(
        displayName: displayName,
        username: username,
        bio: bio,
        photoUrl: photoUrl,
      );

      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> resetPassword({required String email}) async {
    try {
      await _authService.resetPassword(email: email);
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteAccount() async {
    try {
      final uid = _user!.id;
      await _syncService.clearUserData();
      try {
        await _authService.deleteAccount();
      } catch (_) {
        await _activateSession();
        rethrow;
      }
      try {
        await NotificationService.getInstance().suspendAccountAlerts();
      } catch (e) {
        debugPrint('Reminder cleanup failed: $e');
      }
      await StepsService.getInstance().stopForegroundTracking();
      await _db.eraseOwner(uid);
      await ThemeProvider.forget(uid);
      await StepsService.getInstance().clearStepHistory();
      _user = null;
      _state = AuthState.unauthenticated;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _authService.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }
}
