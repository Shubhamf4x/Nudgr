import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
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

  Future<bool> activityPermissionBlocked() async =>
      await _channel.invokeMethod<bool>('activityPermissionBlocked') ?? false;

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

  void listen(
    void Function(int, int, String, int?, List<int>) update,
    void Function() unavailable,
  ) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDailySteps') {
        final values = call.arguments as List;
        update(
          values[0] as int,
          values[1] as int,
          values.length > 2 ? values[2] as String : _todayKey(),
          values.length > 3 ? values[3] as int? : null,
          values.length > 4 ? (values[4] as List).cast<int>() : const [],
        );
      } else if (call.method == 'trackingUnavailable') {
        unavailable();
      }
    });
  }

  void stopListening() => _channel.setMethodCallHandler(null);

  Future<void> refresh() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.reload();
    invalidateToday();
    final history = {for (final day in getStepHistory()) day.date: day};
    final imported = <String>[];
    var changed = false;
    for (final key in prefs.getKeys().where((k) => k.startsWith('step_day_'))) {
      final date = key.substring('step_day_'.length);
      final fields = prefs
          .getString(key)
          ?.split(',')
          .map(int.tryParse)
          .toList();
      if (fields == null || fields.length != 27 || fields.contains(null)) {
        continue;
      }
      final previous = history[date];
      if (previous == null || fields.first! >= previous.stepCount) {
        final candidate = StepDayModel(
          date: date,
          stepCount: fields.first!,
          activeMinutes: fields[1],
          hourly: fields.skip(3).cast<int>().toList(),
          lastUpdated: DateTime.now(),
        );
        if (previous != candidate) {
          history[date] = candidate;
          changed = true;
        }
      }
      imported.add(key);
    }
    if (imported.isNotEmpty) {
      if (changed) await _saveStepHistory(history.values.toList());
      for (final key in imported) {
        if (key != 'step_day_${_todayKey()}') await prefs.remove(key);
      }
    }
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
        if (defaultTargetPlatform == TargetPlatform.iOS)
          'lastTrackedDay': _prefs?.getString('iosLastStepDay'),
      });

  Future<void> stopForegroundTracking() async {
    try {
      await _prefs?.remove('iosLastStepDay');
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

  String? _historyJson;
  List<StepDayModel> _history = const [];

  List<StepDayModel> getStepHistory() {
    final jsonString = _prefs?.getString('step_history');
    if (jsonString == null || jsonString.isEmpty) return [];
    if (jsonString == _historyJson) return List.of(_history);
    try {
      final jsonList = jsonDecode(jsonString) as List<dynamic>;
      final days = <StepDayModel>[];
      for (final item in jsonList.whereType<Map<String, dynamic>>()) {
        try {
          days.add(StepDayModel.fromJson(item));
        } on FormatException {
          continue;
        } on TypeError {
          continue;
        }
      }
      _history = days;
      _historyJson = jsonString;
      return List.of(_history);
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveStepHistory(List<StepDayModel> history) async {
    final jsonList = history.map((e) => e.toJson()).toList();
    final encoded = jsonEncode(jsonList);
    if (!await _prefs!.setString('step_history', encoded)) {
      throw StateError('Could not save step history');
    }
    _history = List.of(history);
    _historyJson = encoded;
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
    String? date,
    int? activeMinutes,
    List<int> hourly = const [],
  }) async {
    final todayKey = date ?? _todayKey();
    final history = getStepHistory();
    final index = history.indexWhere((r) => r.date == todayKey);
    final previous = index < 0 ? null : history[index];
    if (previous != null && previous.stepCount > stepCount) return;
    final record = StepDayModel(
      date: todayKey,
      activeMinutes: activeMinutes ?? previous?.activeMinutes,
      hourly: hourly.isEmpty ? previous?.hourly ?? const [] : hourly,
      stepCount: stepCount,
      sensorBaseline: sensorBaseline,
      lastSensorValue: lastSensorValue,
      lastUpdated: DateTime.now(),
    );

    if (defaultTargetPlatform == TargetPlatform.iOS &&
        todayKey == _todayKey() &&
        _prefs?.getString('iosLastStepDay') != todayKey) {
      _prefs?.setString('iosLastStepDay', todayKey);
    }
    if (previous == record) return;
    if (index >= 0) {
      history[index] = record;
    } else {
      history.add(record);
    }
    _todayCache = record;
    _cacheDate = todayKey;
    await _saveStepHistory(history);
  }

  Future<void> mergeCloudSteps(Map<String, int> days) async {
    if (days.isEmpty) return;
    final history = getStepHistory();
    final indices = {
      for (var i = 0; i < history.length; i++) history[i].date: i,
    };
    final now = DateTime.now();
    var changed = false;
    for (final MapEntry(key: date, value: count) in days.entries) {
      final index = indices[date];
      if (index == null) {
        history.add(
          StepDayModel(date: date, stepCount: count, lastUpdated: now),
        );
      } else {
        if (history[index].stepCount >= count) continue;
        history[index] = history[index].copyWith(
          stepCount: count,
          lastUpdated: now,
        );
      }
      changed = true;
    }
    if (changed) {
      invalidateToday();
      await _saveStepHistory(history);
    }
  }

  Future<void> clearStepHistory() async {
    _historyJson = null;
    _history = const [];
    await _prefs?.remove('step_history');
    await _prefs?.remove('iosLastStepDay');
    await _prefs?.remove('step_goal_notification_date');
    _todayCache = null;
    _cacheDate = '';
  }

  int getDailyGoal() {
    return _prefs?.getInt('step_daily_goal') ?? 10000;
  }

  bool areNotificationsEnabled() {
    return _prefs?.getBool('step_notifications_enabled') ?? true;
  }

  bool hasGoalNotificationBeenSentToday() {
    final lastSent = _prefs?.getString('step_goal_notification_date');
    return lastSent == _todayKey();
  }

  Future<void> markGoalNotificationSent() async {
    await _prefs!.setString('step_goal_notification_date', _todayKey());
  }
}
