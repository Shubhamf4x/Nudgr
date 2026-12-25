import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../shared/models/focus_session_model.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/database_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/sync_service.dart';

enum FocusMode {
  focus('Focus'),
  shortBreak('Short break'),
  longBreak('Long break');

  const FocusMode(this.label);
  final String label;
}

enum FocusStatus { idle, running, paused, breakTime }

class FocusState {
  final FocusStatus status;
  final int totalSeconds;
  final int remainingSeconds;
  final int totalSessions;
  final int focusDuration;
  final int shortBreak;
  final int longBreak;
  final String? taskId;
  final String? taskTitle;
  final List<FocusSessionModel> sessions;
  final bool isLoading;

  const FocusState({
    this.status = FocusStatus.idle,
    this.totalSeconds = 0,
    this.remainingSeconds = 0,
    this.totalSessions = AppConstants.defaultSessionsBeforeLongBreak,
    this.focusDuration = AppConstants.defaultFocusDuration,
    this.shortBreak = AppConstants.defaultShortBreak,
    this.longBreak = AppConstants.defaultLongBreak,
    this.taskId,
    this.taskTitle,
    this.sessions = const [],
    this.isLoading = false,
  });

  FocusState copyWith({
    FocusStatus? status,
    int? totalSeconds,
    int? remainingSeconds,
    int? totalSessions,
    int? focusDuration,
    int? shortBreak,
    int? longBreak,
    String? taskId,
    String? taskTitle,
    List<FocusSessionModel>? sessions,
    bool? isLoading,
  }) => FocusState(
    status: status ?? this.status,
    totalSeconds: totalSeconds ?? this.totalSeconds,
    remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    totalSessions: totalSessions ?? this.totalSessions,
    focusDuration: focusDuration ?? this.focusDuration,
    shortBreak: shortBreak ?? this.shortBreak,
    longBreak: longBreak ?? this.longBreak,
    taskId: taskId ?? this.taskId,
    taskTitle: taskTitle ?? this.taskTitle,
    sessions: sessions ?? this.sessions,
    isLoading: isLoading ?? this.isLoading,
  );

  double get progress =>
      totalSeconds > 0 ? 1.0 - (remainingSeconds / totalSeconds) : 0.0;

  int get totalFocusMinutes => sessions
      .where((s) => s.sessionType == 'focus' && s.isCompleted)
      .fold(0, (sum, s) => sum + s.actualDurationMinutes);

  int get completedSessions =>
      sessions.where((s) => s.sessionType == 'focus' && s.isCompleted).length;

  int get currentSession {
    final count = completedSessions;
    return count == 0 ? 0 : (count - 1) % totalSessions + 1;
  }

  int get todayFocusMinutes {
    final today = DateTime.now();
    return sessions
        .where(
          (s) =>
              s.sessionType == 'focus' &&
              s.isCompleted &&
              s.startTime.year == today.year &&
              s.startTime.month == today.month &&
              s.startTime.day == today.day,
        )
        .fold(0, (sum, s) => sum + s.actualDurationMinutes);
  }
}

class FocusProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.getInstance();
  final SyncService _sync;
  final DateTime Function() _now;
  final void Function(DateTime? at, String title) _alert;
  FocusProvider({
    DateTime Function()? now,
    SyncService? sync,
    void Function(DateTime? at, String title)? alert,
  }) : _now = now ?? DateTime.now,
       _sync = sync ?? SyncService.getInstance(),
       _alert = alert ?? NotificationService.setFocusAlert {
    _restore();
  }

  static const _durationsKey = 'focus_durations';
  static const _timerKey = 'focus_timer';

  void _restore() {
    final prefs = _db.prefsOrNull;
    if (prefs == null) return;
    try {
      final saved = jsonDecode(prefs.getString(_durationsKey) ?? 'null');
      if (saved is List && saved.length == 3) {
        final minutes = [for (final v in saved) (v as int).clamp(1, 360)];
        _state = _state.copyWith(
          focusDuration: minutes[0],
          shortBreak: minutes[1],
          longBreak: minutes[2],
        );
      }
      final timer = jsonDecode(prefs.getString(_timerKey) ?? 'null');
      if (timer is! Map) return;
      _mode = FocusMode.values.byName(timer['mode'] as String);
      final deadline = DateTime.tryParse('${timer['deadline']}');
      final total = timer['total'] as int;
      final remaining = (timer['remaining'] as int).clamp(0, total);
      _state = _state.copyWith(
        status: deadline == null
            ? FocusStatus.paused
            : isBreak
            ? FocusStatus.breakTime
            : FocusStatus.running,
        totalSeconds: total,
        remainingSeconds: remaining,
      );
      if (deadline == null) return;
      _deadline = deadline;
      _startTicking();
      _alert(deadline, isBreak ? 'Break finished' : 'Focus session complete');
      scheduleMicrotask(refresh);
    } catch (_) {
      _state = _state.copyWith(
        status: FocusStatus.idle,
        totalSeconds: 0,
        remainingSeconds: 0,
      );
      _forget();
    }
  }

  void _remember() {
    unawaited(
      _db.prefsOrNull?.setString(
        _timerKey,
        jsonEncode({
          'mode': _mode.name,
          'total': _state.totalSeconds,
          'remaining': _state.remainingSeconds,
          'deadline': _deadline?.toIso8601String(),
        }),
      ),
    );
  }

  void _forget() => unawaited(_db.prefsOrNull?.remove(_timerKey));

  void _startTicking() {
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => refresh(),
    );
  }

  Timer? _timer;
  FocusState _state = const FocusState();

  FocusState get state => _state;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> loadData() async {
    _state = _state.copyWith(isLoading: true);
    notifyListeners();

    final sessions = _db.getFocusSessions();

    _state = _state.copyWith(sessions: sessions, isLoading: false);
    notifyListeners();
  }

  DateTime? _deadline;
  FocusMode _mode = FocusMode.focus;
  FocusMode get mode => _mode;
  bool get isBreak => _mode != FocusMode.focus;
  int get minutes => switch (_mode) {
    FocusMode.focus => _state.focusDuration,
    FocusMode.shortBreak => _state.shortBreak,
    FocusMode.longBreak => _state.longBreak,
  };

  void selectMode(FocusMode mode) {
    if (_state.status != FocusStatus.idle || mode == _mode) return;
    _mode = mode;
    notifyListeners();
  }

  void start({bool asBreak = false}) {
    if (asBreak) _mode = FocusMode.shortBreak;
    _state = _state.copyWith(
      totalSeconds: minutes * 60,
      remainingSeconds: minutes * 60,
    );
    resume();
  }

  void resume() {
    _state = _state.copyWith(
      status: isBreak ? FocusStatus.breakTime : FocusStatus.running,
    );
    _deadline = _now().add(Duration(seconds: _state.remainingSeconds));
    _startTicking();
    _remember();
    _alert(_deadline, isBreak ? 'Break finished' : 'Focus session complete');
    notifyListeners();
  }

  void refresh() {
    if (_disposed || _deadline == null) return;
    final millis = _deadline!.difference(_now()).inMilliseconds;
    if (millis <= 0) {
      _state = _state.copyWith(remainingSeconds: 0);
      if (!isBreak) {
        _saveSession(
          actualMinutes: _state.totalSeconds ~/ 60,
          completed: true,
          end: _deadline!,
        );
      }
      _idle();
    } else {
      final seconds = (millis + 999) ~/ 1000;
      if (seconds != _state.remainingSeconds) {
        _state = _state.copyWith(remainingSeconds: seconds);
        notifyListeners();
      }
    }
  }

  void pause() {
    if (_deadline == null) return;
    final previous = _deadline;
    refresh();
    if (previous != _deadline) return;
    _timer?.cancel();
    _deadline = null;
    _state = _state.copyWith(status: FocusStatus.paused);
    _remember();
    _alert(null, '');
    notifyListeners();
  }

  Future<void> resetHistory() async {
    final sessions = _db.getFocusSessions();
    _alert(null, '');
    final ids = sessions
        .where((s) => s.sessionType == 'focus')
        .map((s) => s.id)
        .toSet();
    final remaining = sessions.where((s) => s.sessionType != 'focus').toList();
    _mode = FocusMode.focus;
    _state = _state.copyWith(sessions: remaining);
    _idle();
    if (ids.isEmpty) return;
    await Future.wait([
      _db.saveFocusSessions(remaining),
      _sync.deleteFocusSessionsFromFirestore(ids),
    ]);
  }

  void skip() {
    if (_state.status == FocusStatus.idle) return;
    refresh();
    if (!isBreak && _state.status != FocusStatus.idle) {
      final elapsed = (_state.totalSeconds - _state.remainingSeconds) ~/ 60;
      if (elapsed > 0) {
        _saveSession(actualMinutes: elapsed, completed: false, end: _now());
      }
    }
    _alert(null, '');
    _idle();
  }

  void _idle() {
    _timer?.cancel();
    _deadline = null;
    _forget();
    _state = _state.copyWith(
      status: FocusStatus.idle,
      totalSeconds: 0,
      remainingSeconds: 0,
    );
    notifyListeners();
  }

  void _saveSession({
    required int actualMinutes,
    required bool completed,
    required DateTime end,
  }) {
    final session = FocusSessionModel(
      id: end.millisecondsSinceEpoch.toString(),
      taskId: _state.taskId,
      taskTitle: _state.taskTitle,
      userId: '',
      durationMinutes: _state.focusDuration,
      actualDurationMinutes: actualMinutes,
      sessionType: 'focus',
      sessionNumber: _state.currentSession % _state.totalSessions + 1,
      isCompleted: completed,
      startTime: end.subtract(
        Duration(seconds: _state.totalSeconds - _state.remainingSeconds),
      ),
      endTime: end,
      createdAt: end,
      isSynced: false,
    );
    _db.saveFocusSession(session);
    _sync.saveFocusSessionToFirestore(session);
    _state = _state.copyWith(sessions: [..._state.sessions, session]);
  }

  void setDurations({int? focusDuration, int? shortBreak, int? longBreak}) {
    _state = _state.copyWith(
      focusDuration: focusDuration,
      shortBreak: shortBreak,
      longBreak: longBreak,
    );
    unawaited(
      _db.prefsOrNull?.setString(
        _durationsKey,
        jsonEncode([_state.focusDuration, _state.shortBreak, _state.longBreak]),
      ),
    );
    notifyListeners();
  }
}
