import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/models/focus_session_model.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/database_service.dart';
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
  final int currentSession;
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
    this.currentSession = 1,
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
    int? currentSession,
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
    currentSession: currentSession ?? this.currentSession,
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

  int get currentStreak {
    if (sessions.isEmpty) return 0;
    int streak = 0;
    final today = DateTime.now();
    var checkDate = DateTime(today.year, today.month, today.day);

    for (int i = 0; i < 365; i++) {
      final hasSession = sessions.any(
        (s) =>
            s.isCompleted &&
            s.startTime.year == checkDate.year &&
            s.startTime.month == checkDate.month &&
            s.startTime.day == checkDate.day,
      );
      if (hasSession) {
        streak++;
        checkDate = checkDate.subtract(const Duration(days: 1));
      } else if (i == 0) {
        checkDate = checkDate.subtract(const Duration(days: 1));
        continue;
      } else {
        break;
      }
    }
    return streak;
  }
}

class FocusProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.getInstance();
  final SyncService _sync = SyncService.getInstance();
  final DateTime Function() _now;
  FocusProvider({DateTime Function()? now}) : _now = now ?? DateTime.now;
  Timer? _timer;
  FocusState _state = const FocusState();

  FocusState get state => _state;

  @override
  void dispose() {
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
    _timer?.cancel();
    _timer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => refresh(),
    );
    notifyListeners();
  }

  void refresh() {
    if (_deadline == null) return;
    final millis = _deadline!.difference(_now()).inMilliseconds;
    if (millis <= 0) {
      _state = _state.copyWith(remainingSeconds: 0);
      final deadline = _deadline!;
      _finish(completed: true);
      if (isBreak && _deadline != null) {
        _deadline = deadline.add(Duration(seconds: _state.totalSeconds));
        refresh();
      }
    } else {
      final seconds = (millis + 999) ~/ 1000;
      if (seconds != _state.remainingSeconds) {
        _state = _state.copyWith(remainingSeconds: seconds);
        notifyListeners();
      }
    }
  }

  void pause() {
    final previous = _deadline;
    refresh();
    if (previous != _deadline) return;
    _timer?.cancel();
    _deadline = null;
    _state = _state.copyWith(status: FocusStatus.paused);
    notifyListeners();
  }

  void stop() {
    if (!isBreak && _state.status != FocusStatus.idle) {
      final elapsed = (_state.totalSeconds - _state.remainingSeconds) ~/ 60;
      if (elapsed > 0) _saveSession(actualMinutes: elapsed, completed: false);
    }
    _idle();
  }

  void _idle() {
    _timer?.cancel();
    _deadline = null;
    _mode = FocusMode.focus;
    _state = _state.copyWith(
      status: FocusStatus.idle,
      totalSeconds: 0,
      remainingSeconds: 0,
    );
    notifyListeners();
  }

  void skip() {
    if (_state.status == FocusStatus.idle) {
      selectMode(isBreak ? FocusMode.focus : FocusMode.shortBreak);
      return;
    }
    _finish(completed: false);
  }

  void _finish({required bool completed}) {
    if (isBreak || _state.status == FocusStatus.idle) {
      _idle();
      return;
    }
    final elapsed = (_state.totalSeconds - _state.remainingSeconds) ~/ 60;
    if (elapsed > 0 || completed) {
      _saveSession(actualMinutes: elapsed, completed: completed);
    }
    final long = completed && _state.currentSession % _state.totalSessions == 0;
    if (completed) {
      _state = _state.copyWith(
        currentSession: long ? 1 : _state.currentSession + 1,
      );
    }
    _mode = long ? FocusMode.longBreak : FocusMode.shortBreak;
    start();
  }

  void _saveSession({required int actualMinutes, required bool completed}) {
    final session = FocusSessionModel(
      id: _now().millisecondsSinceEpoch.toString(),
      taskId: _state.taskId,
      taskTitle: _state.taskTitle,
      userId: '',
      durationMinutes: _state.focusDuration,
      actualDurationMinutes: actualMinutes,
      sessionType: 'focus',
      sessionNumber: _state.currentSession,
      isCompleted: completed,
      startTime: _now().subtract(
        Duration(seconds: _state.totalSeconds - _state.remainingSeconds),
      ),
      endTime: _now(),
      createdAt: _now(),
      isSynced: false,
    );
    _db.saveFocusSession(session);
    _sync.saveFocusSessionToFirestore(session);
    _state = _state.copyWith(sessions: [..._state.sessions, session]);
  }

  void setTask(String? taskId, String? taskTitle) {
    _state = _state.copyWith(taskId: taskId, taskTitle: taskTitle);
    notifyListeners();
  }

  void setDurations({int? focusDuration, int? shortBreak, int? longBreak}) {
    _state = _state.copyWith(
      focusDuration: focusDuration,
      shortBreak: shortBreak,
      longBreak: longBreak,
    );
    notifyListeners();
  }
}
