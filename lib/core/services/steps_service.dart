import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/step_model.dart';

class StepsService {
  static StepsService? _instance;
  static SharedPreferences? _prefs;
  static const _channel = MethodChannel('com.nudgr.nudgr/step_counter');
  StepDayModel? _todayCache;
  String _cacheDate = '';

  StepsService._();

  static StepsService getInstance() {
    _instance ??= StepsService._();
    return _instance!;
  }

  void invalidateToday() {
    _todayCache = null;
    _cacheDate = '';
  }

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
  }

  Future<bool> isSensorAvailable() async {
    try {
      final result = await _channel.invokeMethod<bool>('isSensorAvailable');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestActivityPermission() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'requestActivityPermission',
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isActivityPermissionGranted() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'isActivityPermissionGranted',
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  void listen(void Function(int, int) update, void Function() unavailable) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDailySteps') {
        final values = (call.arguments as List).cast<int>();
        update(values[0], values[1]);
      } else if (call.method == 'trackingUnavailable') {
        unavailable();
      }
    });
  }

  void stopListening() => _channel.setMethodCallHandler(null);

  Future<void> refresh() async {
    await _prefs?.reload();
    invalidateToday();
  }

  Future<bool> notificationVisible() async =>
      await _channel.invokeMethod<bool>('notificationVisible') ?? false;

  Future<void> openNotificationSettings() =>
      _channel.invokeMethod<void>('openNotificationSettings');

  Future<void> startForegroundTracking({required int goal}) =>
      _channel.invokeMethod<void>('startForegroundTracking', {
        'steps': getTodayRecord()?.stepCount ?? 0,
        'date': _todayKey(),
        'goal': goal,
      });

  Future<void> stopForegroundTracking() async {
    try {
      await _channel.invokeMethod('stopForegroundTracking');
      await refresh();
    } catch (_) {}
  }

  int? getForegroundSteps() {
    if (_prefs == null) return null;
    final date = _prefs!.getString('step_fg_date');
    if (date != _todayKey()) return null;
    return _prefs!.getInt('step_fg_steps') ?? 0;
  }

  int getForegroundCounter() => _prefs?.getInt('step_fg_last_counter') ?? -1;

  bool get foregroundTrackingStopped =>
      _prefs?.get('step_fg_stopped') == true ||
      _prefs?.get('step_fg_stopped') == 1;

  Future<void> setForegroundTrackingStopped(bool stopped) async {
    await _prefs?.setBool('step_fg_stopped', stopped);
  }

  Future<void> sendNotification(String title, String body) async {
    try {
      await _channel.invokeMethod('sendNotification', {
        'title': title,
        'body': body,
      });
    } catch (_) {}
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  List<StepDayModel> getStepHistory() {
    final jsonString = _prefs?.getString('step_history');
    if (jsonString == null || jsonString.isEmpty) return [];
    try {
      final jsonList = jsonDecode(jsonString) as List<dynamic>;
      return jsonList
          .map((e) => StepDayModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveStepHistory(List<StepDayModel> history) async {
    final jsonList = history.map((e) => e.toJson()).toList();
    await _prefs!.setString('step_history', jsonEncode(jsonList));
  }

  StepDayModel? getTodayRecord() {
    final todayKey = _todayKey();
    if (_cacheDate == todayKey) return _todayCache;
    final history = getStepHistory();
    try {
      _todayCache = history.firstWhere((r) => r.date == todayKey);
    } catch (_) {
      _todayCache = null;
    }
    _cacheDate = todayKey;
    return _todayCache;
  }

  Future<void> updateTodaySteps({
    required int stepCount,
    required int sensorBaseline,
    required int lastSensorValue,
  }) async {
    final todayKey = _todayKey();
    final record = StepDayModel(
      date: todayKey,
      stepCount: stepCount,
      sensorBaseline: sensorBaseline,
      lastSensorValue: lastSensorValue,
      lastUpdated: DateTime.now(),
    );

    final history = getStepHistory();
    final index = history.indexWhere((r) => r.date == todayKey);
    if (index >= 0) {
      history[index] = record;
    } else {
      history.add(record);
    }
    _todayCache = record;
    _cacheDate = todayKey;
    await _saveStepHistory(history);
  }

  Future<void> mergeCloudStepDay(String date, int stepCount) async {
    final history = getStepHistory();
    final index = history.indexWhere((r) => r.date == date);

    if (index >= 0) {
      final local = history[index];
      if (local.stepCount >= stepCount) return;
      history[index] = StepDayModel(
        date: date,
        stepCount: stepCount,
        sensorBaseline: local.sensorBaseline,
        lastSensorValue: local.lastSensorValue,
        lastUpdated: DateTime.now(),
      );
    } else {
      history.add(
        StepDayModel(
          date: date,
          stepCount: stepCount,
          lastUpdated: DateTime.now(),
        ),
      );
    }

    await _saveStepHistory(history);
    if (date == _todayKey()) {
      _todayCache = null;
      _cacheDate = '';
    }
  }

  Future<void> clearStepHistory() async {
    await _prefs?.remove('step_history');
    await _prefs?.remove('step_goal_notification_date');
    _todayCache = null;
    _cacheDate = '';
  }

  int getDailyGoal() {
    return _prefs?.getInt('step_daily_goal') ?? 10000;
  }

  Future<void> setDailyGoal(int goal) async {
    await _prefs!.setInt('step_daily_goal', goal);
  }

  bool areNotificationsEnabled() {
    return _prefs?.getBool('step_notifications_enabled') ?? true;
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    await _prefs!.setBool('step_notifications_enabled', enabled);
  }

  bool hasGoalNotificationBeenSentToday() {
    final lastSent = _prefs?.getString('step_goal_notification_date');
    return lastSent == _todayKey();
  }

  Future<void> markGoalNotificationSent() async {
    await _prefs!.setString('step_goal_notification_date', _todayKey());
  }
}
