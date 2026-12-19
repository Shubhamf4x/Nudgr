import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../shared/models/step_model.dart';
import '../../core/services/steps_service.dart';
import '../../core/services/sync_service.dart';

class StepsState {
  final int todaySteps;
  final int dailyGoal;
  final List<StepDayModel> history;
  final bool isTracking;
  final bool hasPermission;
  final bool hasSensor;
  final bool isLoading;
  final bool goalNotificationShown;

  const StepsState({
    this.todaySteps = 0,
    this.dailyGoal = 10000,
    this.history = const [],
    this.isTracking = false,
    this.hasPermission = false,
    this.hasSensor = false,
    this.isLoading = true,
    this.goalNotificationShown = false,
  });

  StepsState copyWith({
    int? todaySteps,
    int? dailyGoal,
    List<StepDayModel>? history,
    bool? isTracking,
    bool? hasPermission,
    bool? hasSensor,
    bool? isLoading,
    bool? goalNotificationShown,
  }) => StepsState(
    todaySteps: todaySteps ?? this.todaySteps,
    dailyGoal: dailyGoal ?? this.dailyGoal,
    history: history ?? this.history,
    isTracking: isTracking ?? this.isTracking,
    hasPermission: hasPermission ?? this.hasPermission,
    hasSensor: hasSensor ?? this.hasSensor,
    isLoading: isLoading ?? this.isLoading,
    goalNotificationShown: goalNotificationShown ?? this.goalNotificationShown,
  );
}

class StepsProvider extends ChangeNotifier with WidgetsBindingObserver {
  StepsProvider() {
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_disposed) {
      unawaited(initialize());
    }
  }

  final StepsService _stepsService = StepsService.getInstance();
  final SyncService _sync = SyncService.getInstance();
  StepsState _state = const StepsState();
  DateTime _lastCloudSync = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastSyncedSteps = -1;
  String? _lastDay;
  Timer? _flush;

  StepsState get state => _state;

  bool notificationVisible = true;
  bool _disposed = false;
  bool _acceptSteps = false;
  Future<void>? _pendingRefresh;

  @override
  void dispose() {
    _flush?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _disposed = true;
    _stepsService.stopListening();
    super.dispose();
  }

  Future<void> initialize() =>
      _pendingRefresh ??= _refresh().whenComplete(() => _pendingRefresh = null);

  Future<void> _refresh() async {
    await _stepsService.refresh();
    final sensor = await _stepsService.isSensorAvailable();
    final permission = await _stepsService.isActivityPermissionGranted();
    final visible = !sensor || await _stepsService.notificationVisible();
    if (_disposed) return;
    notificationVisible = visible;
    final enabled = sensor && permission;
    if (!enabled) _acceptSteps = false;
    final goal = _stepsService.getDailyGoal();
    final native = _stepsService.getForegroundSteps() ?? 0;
    final local = _stepsService.getTodayRecord()?.stepCount ?? 0;
    final steps = native > local ? native : local;
    if (native > local) {
      final counter = _stepsService.getForegroundCounter();
      unawaited(
        _stepsService.updateTodaySteps(
          stepCount: native,
          sensorBaseline: counter - native,
          lastSensorValue: counter,
        ),
      );
    }
    _state = _state.copyWith(
      isTracking: enabled && _state.isTracking,
      hasSensor: sensor,
      hasPermission: permission,
      dailyGoal: goal,
      todaySteps: steps,
      history: _stepsService.getStepHistory(),
      isLoading: false,
      goalNotificationShown: _stepsService.hasGoalNotificationBeenSentToday(),
    );
    notifyListeners();
    if (enabled &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) {
      await _startTracking();
    }
  }

  Future<bool>? _prompt;
  Future<bool> requestAccess() =>
      _prompt ??= _requestAccess().whenComplete(() => _prompt = null);

  Future<bool> _requestAccess() async {
    if (_disposed || !_state.hasSensor || _state.hasPermission) return false;
    if (await _stepsService.activityPermissionBlocked()) return true;
    if (_disposed) return false;
    final granted = await _stepsService.requestActivityPermission();
    if (granted && !_disposed) {
      await _pendingRefresh;
      if (!_disposed && !_state.hasPermission) await initialize();
    }
    return false;
  }

  Future<void> enableNotification() async {
    await Permission.notification.request();
    if (_disposed) return;
    if (!await _stepsService.notificationVisible()) {
      await _stepsService.openNotificationSettings();
    }
    if (!_disposed) await initialize();
  }

  Future<void> _startTracking() async {
    _acceptSteps = true;
    _stepsService.listen(_onStepUpdate, _unavailable);
    try {
      await _stepsService.startForegroundTracking(goal: _state.dailyGoal);
    } on Exception {
      _unavailable();
    }
  }

  void _unavailable() {
    if (_disposed) return;
    _acceptSteps = false;
    _state = _state.copyWith(isTracking: false);
    notifyListeners();
  }

  Future<void> updateDailyGoal(int goal) async {
    await _stepsService.setDailyGoal(goal);
    if (_disposed) return;
    _state = _state.copyWith(dailyGoal: goal);
    notifyListeners();
    if (_acceptSteps) await _startTracking();
  }

  void _onStepUpdate(
    int todaySteps,
    int sensorValue,
    String date,
    int? activeMinutes,
    List<int> hourly,
  ) {
    if (_disposed || !_acceptSteps) return;
    _stepsService.updateTodaySteps(
      date: date,
      activeMinutes: activeMinutes,
      hourly: hourly,
      stepCount: todaySteps,
      sensorBaseline: sensorValue - todaySteps,
      lastSensorValue: sensorValue,
    );
    final current = _stepsService.getTodayRecord();
    if (current?.date != date) {
      _state = _state.copyWith(history: _stepsService.getStepHistory());
      notifyListeners();
      return;
    }
    todaySteps = current!.stepCount;
    _state = _state.copyWith(
      todaySteps: todaySteps,
      history: _stepsService.getStepHistory(),
      isTracking: true,
      goalNotificationShown: _stepsService.hasGoalNotificationBeenSentToday(),
    );
    notifyListeners();

    _checkGoalNotification(todaySteps);
    _syncStepToFirestore(todaySteps);
  }

  void _checkGoalNotification(int todaySteps) {
    if (notificationsEnabled &&
        todaySteps >= _state.dailyGoal &&
        !_state.goalNotificationShown &&
        !_stepsService.hasGoalNotificationBeenSentToday()) {
      _state = _state.copyWith(goalNotificationShown: true);
      notifyListeners();
      _stepsService.markGoalNotificationSent();
      _stepsService.sendNotification(
        'Nudgr Steps',
        'Daily step goal reached! ${_state.dailyGoal} steps today.',
      );
    }
  }

  void _syncStepToFirestore(int todaySteps) {
    try {
      final todayKey = _stepsService.getTodayRecord()?.date ?? '';
      if (todayKey.isEmpty) return;
      final now = DateTime.now();
      if (_lastDay == todayKey && todaySteps == _lastSyncedSteps) return;
      final delay = const Duration(minutes: 1) - now.difference(_lastCloudSync);
      if (_lastDay == todayKey && delay > Duration.zero) {
        _flush ??= Timer(delay, () {
          _flush = null;
          final record = _stepsService.getTodayRecord();
          if (!_disposed && record != null) {
            _syncStepToFirestore(record.stepCount);
          }
        });
        return;
      }
      _lastDay = todayKey;
      _lastCloudSync = now;
      _lastSyncedSteps = todaySteps;
      _sync.saveStepDayToFirestore(todayKey, todaySteps);
    } catch (_) {}
  }

  Future<void> toggleNotifications(bool enabled) async {
    await _stepsService.setNotificationsEnabled(enabled);
    _state = _state.copyWith();
    notifyListeners();
  }

  bool get notificationsEnabled => _stepsService.areNotificationsEnabled();

  StepDayModel? getRecordForDate(DateTime date) {
    final key =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    try {
      return _state.history.firstWhere((r) => r.date == key);
    } catch (_) {
      return null;
    }
  }
}
