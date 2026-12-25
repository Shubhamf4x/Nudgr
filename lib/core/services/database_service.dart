import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/task_model.dart';
import '../../shared/models/note_model.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/focus_session_model.dart';
import '../../shared/models/food_entry.dart';

class DatabaseService {
  static DatabaseService? _instance;
  static SharedPreferences? _prefs;

  DatabaseService._();

  static DatabaseService getInstance() {
    _instance ??= DatabaseService._();
    return _instance!;
  }

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    await _ensureDefaultCategories();
  }

  Future<void> _ensureDefaultCategories() async {
    if (getCategories().isNotEmpty) return;
    final now = DateTime.now();
    final defaults = [
      CategoryModel(
        id: 'work',
        name: 'Work',
        colorIndex: 0,
        userId: '',
        createdAt: now,
        updatedAt: now,
      ),
      CategoryModel(
        id: 'study',
        name: 'Study',
        colorIndex: 1,
        userId: '',
        createdAt: now,
        updatedAt: now,
      ),
      CategoryModel(
        id: 'personal',
        name: 'Personal',
        colorIndex: 2,
        userId: '',
        createdAt: now,
        updatedAt: now,
      ),
      CategoryModel(
        id: 'fitness',
        name: 'Fitness',
        colorIndex: 4,
        userId: '',
        createdAt: now,
        updatedAt: now,
      ),
    ];
    await saveCategories(defaults);
  }

  SharedPreferences get prefs => _prefs!;
  SharedPreferences? get prefsOrNull => _prefs;

  static const String _tasksKey = 'tasks';
  static const String _notesKey = 'notes';
  static const String _categoriesKey = 'categories';
  static const String _focusSessionsKey = 'focus_sessions';
  static const _foodKey = 'food_diary';

  final _pendingWrites = <String, Future<void>>{};
  final _latest = <String, String>{};
  String? _readRecords(String key) => _latest[key] ?? _prefs!.getString(key);
  Future<void> _writeRecords(String key, List<Map<String, dynamic>> records) {
    final snapshot = jsonEncode(records);
    if (_latest[key] == snapshot) return _pendingWrites[key]!;
    _latest[key] = snapshot;
    final previous = _pendingWrites[key] ?? Future<void>.value();
    late final Future<void> write;
    write = previous
        .catchError((Object _) {})
        .then((_) async {
          if (!await _prefs!.setString(key, snapshot)) {
            throw StateError('Could not save $key');
          }
        })
        .whenComplete(() {
          if (identical(_pendingWrites[key], write)) {
            _pendingWrites.remove(key);
            _latest.remove(key);
          }
        });
    _pendingWrites[key] = write;
    return write;
  }

  Future<void> saveTasks(List<TaskModel> tasks) async {
    final jsonList = tasks.map((t) => t.toJson()).toList();
    await _writeRecords(_tasksKey, jsonList);
  }

  List<TaskModel> getTasks() {
    final jsonString = _readRecords(_tasksKey);
    if (jsonString == null) return [];
    final jsonList = jsonDecode(jsonString) as List<dynamic>;
    return jsonList
        .map((e) => TaskModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveTask(TaskModel task) async {
    final tasks = getTasks();
    final index = tasks.indexWhere((t) => t.id == task.id);
    if (index >= 0) {
      tasks[index] = task;
    } else {
      tasks.add(task);
    }
    await saveTasks(tasks);
  }

  Future<void> deleteTask(String taskId) async {
    final tasks = getTasks();
    tasks.removeWhere((t) => t.id == taskId);
    await saveTasks(tasks);
  }

  Future<void> saveNotes(List<NoteModel> notes) async {
    final jsonList = notes.map((n) => n.toJson()).toList();
    await _writeRecords(_notesKey, jsonList);
  }

  List<NoteModel> getNotes() {
    final jsonString = _readRecords(_notesKey);
    if (jsonString == null) return [];
    final jsonList = jsonDecode(jsonString) as List<dynamic>;
    return jsonList
        .map((e) => NoteModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveNote(NoteModel note) async {
    final notes = getNotes();
    final index = notes.indexWhere((n) => n.id == note.id);
    if (index >= 0) {
      notes[index] = note;
    } else {
      notes.add(note);
    }
    await saveNotes(notes);
  }

  Future<void> deleteNote(String noteId) async {
    final notes = getNotes();
    notes.removeWhere((n) => n.id == noteId);
    await saveNotes(notes);
  }

  Future<void> saveCategories(List<CategoryModel> categories) async {
    final jsonList = categories.map((c) => c.toJson()).toList();
    await _writeRecords(_categoriesKey, jsonList);
  }

  List<CategoryModel> getCategories() {
    final jsonString = _readRecords(_categoriesKey);
    if (jsonString == null) return [];
    final jsonList = jsonDecode(jsonString) as List<dynamic>;
    return jsonList
        .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveCategory(CategoryModel category) async {
    final categories = getCategories();
    final index = categories.indexWhere((c) => c.id == category.id);
    if (index >= 0) {
      categories[index] = category;
    } else {
      categories.add(category);
    }
    await saveCategories(categories);
  }

  Future<void> deleteCategory(String categoryId) async {
    final categories = getCategories();
    categories.removeWhere((c) => c.id == categoryId);
    await saveCategories(categories);
  }

  Future<void> saveFocusSessions(List<FocusSessionModel> sessions) async {
    final jsonList = sessions.map((s) => s.toJson()).toList();
    await _writeRecords(_focusSessionsKey, jsonList);
  }

  List<FocusSessionModel> getFocusSessions() {
    final jsonString = _readRecords(_focusSessionsKey);
    if (jsonString == null) return [];
    final jsonList = jsonDecode(jsonString) as List<dynamic>;
    return jsonList
        .map((e) => FocusSessionModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveFocusSession(FocusSessionModel session) async {
    final sessions = getFocusSessions();
    final index = sessions.indexWhere((s) => s.id == session.id);
    if (index >= 0) {
      sessions[index] = session;
    } else {
      sessions.add(session);
    }
    await saveFocusSessions(sessions);
  }

  static const _targetsKey = 'nutrition_targets';
  static const _targetsTimeKey = 'nutrition_targets_at';
  static const _targetLabels = ['Energy', 'Carbs', 'Fat', 'Protein'];

  List<Map<String, dynamic>> getTargetRecords() {
    final at = _prefs!.getString(_targetsTimeKey);
    final values = nutritionTargets;
    if (values.isEmpty && at == null) return [];
    return [
      {
        'id': 'targets',
        for (final label in _targetLabels) label.toLowerCase(): values[label],
        'updatedAt': ?at,
      },
    ];
  }

  Future<void> saveTargetRecords(List<Map<String, dynamic>> records) async {
    final row = records.where((r) => r['id'] == 'targets').firstOrNull;
    if (row == null) return;
    await saveNutritionTargets({
      for (final label in _targetLabels)
        if (row[label.toLowerCase()] case final num value)
          label: value.toDouble(),
    }, at: row['updatedAt'] as String?);
  }

  Map<String, double> get nutritionTargets {
    final raw = _prefs!.getString(_targetsKey);
    if (raw == null) return {};
    return (jsonDecode(raw) as Map<String, dynamic>).map(
      (k, v) => MapEntry(k, (v as num).toDouble()),
    );
  }

  Future<void> saveNutritionTargets(
    Map<String, double> values, {
    String? at,
  }) async {
    if (!await _prefs!.setString(_targetsKey, jsonEncode(values)) ||
        (at != null && !await _prefs!.setString(_targetsTimeKey, at))) {
      throw StateError('Could not save nutrition targets');
    }
  }

  List<FoodEntry> getFoodDiary() {
    final data = _readRecords(_foodKey);
    if (data == null) return [];
    return (jsonDecode(data) as List)
        .map((row) => FoodEntry.fromJson(row))
        .toList();
  }

  Future<void> saveFoodDiary(List<FoodEntry> entries) =>
      _writeRecords(_foodKey, entries.map((item) => item.toJson()).toList());

  Future<void> saveFoodEntry(FoodEntry entry) {
    final entries = getFoodDiary();
    final index = entries.indexWhere((item) => item.id == entry.id);
    if (index == -1) {
      entries.add(entry);
    } else {
      entries[index] = entry;
    }
    return saveFoodDiary(entries);
  }

  Future<void> deleteFoodEntry(String id) =>
      saveFoodDiary(getFoodDiary().where((entry) => entry.id != id).toList());

  bool _accountKey(String key) =>
      const {
        'tasks',
        'notes',
        'categories',
        'focus_sessions',
        _foodKey,
        _targetsKey,
        _targetsTimeKey,
        'focus_durations',
        'focus_timer',
        'conversations',
        'profile_image_path',
        'profile_photo_v1',
        'notifications',
        'world_clock_cities',
        'world_clock_countries',
        'world_clock_24h',
      }.contains(key) ||
      key.startsWith('messages_') ||
      key.startsWith('nudgr_chat_') ||
      key.startsWith('step_');

  Future<void> activateOwner(String uid, String? owner) async {
    await Future.wait(_pendingWrites.values.toList());
    final prefs = _prefs!;
    if (owner == uid && !prefs.containsKey('switching_owner')) {
      final legacy = prefs.getString('sync_queue');
      if (legacy != null && !prefs.containsKey('sync_queue:$uid')) {
        await prefs.setString('sync_queue:$uid', legacy);
      }
      await prefs.remove('sync_queue');
      return;
    }
    final keys = prefs.getKeys().where(_accountKey).toList();
    final oldKey = owner == null
        ? 'unassigned_local_backup'
        : 'local_backup:$owner';
    if (!prefs.containsKey('switching_owner')) {
      if (owner != null || !prefs.containsKey(oldKey)) {
        await prefs.setString(
          oldKey,
          jsonEncode({for (final k in keys) k: prefs.get(k)}),
        );
      }
      if (owner != null && prefs.containsKey('sync_queue')) {
        await prefs.setString(
          'sync_queue:$owner',
          prefs.getString('sync_queue')!,
        );
      }
      await prefs.setBool('switching_owner', true);
    }
    if (owner == null &&
        prefs.containsKey('sync_queue') &&
        !prefs.containsKey('unassigned_queue_backup')) {
      await prefs.setString(
        'unassigned_queue_backup',
        prefs.getString('sync_queue')!,
      );
    }
    await prefs.remove('sync_queue');
    for (final k in keys) {
      await prefs.remove(k);
    }
    final saved = prefs.getString('local_backup:$uid');
    if (saved != null) {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      for (final e in data.entries) {
        final v = e.value;
        if (v is String) await prefs.setString(e.key, v);
        if (v is bool) await prefs.setBool(e.key, v);
        if (v is int) await prefs.setInt(e.key, v);
        if (v is List) await prefs.setStringList(e.key, v.cast<String>());
      }
    }
    await _ensureDefaultCategories();
    await setDataOwnerUid(uid);
    await prefs.remove('switching_owner');
  }

  Future<void> eraseOwner(String uid) async {
    await Future.wait(_pendingWrites.values.toList());
    for (final k in _prefs!.getKeys().where(_accountKey).toList()) {
      await _prefs!.remove(k);
    }
    for (final k in [
      'local_backup:$uid',
      'sync_queue:$uid',
      'last_sync:$uid',
      'appearance:$uid',
      _dataOwnerKey,
    ]) {
      await _prefs!.remove(k);
    }
  }

  Future<void> clearAll() async {
    await _prefs!.remove(_tasksKey);
    await _prefs!.remove(_notesKey);
    await _prefs!.remove(_categoriesKey);
    await _prefs!.remove(_focusSessionsKey);
    await _prefs!.remove('profile_photo_v1');
    await _prefs!.remove('profile_image_path');
    await _prefs!.remove(_foodKey);
    await _prefs!.remove(_targetsKey);
    await _prefs!.remove(_targetsTimeKey);
    await _prefs!.remove('focus_durations');
    await _prefs!.remove('focus_timer');
    for (final key in _prefs!.getKeys().where(
      (k) =>
          k == 'conversations' ||
          k.startsWith('messages_') ||
          k.startsWith('nudgr_chat_'),
    )) {
      await _prefs!.remove(key);
    }
    await _prefs!.remove(_dataOwnerKey);
  }

  static const String _dataOwnerKey = 'local_data_owner_uid';

  String? getDataOwnerUid() => _prefs!.getString(_dataOwnerKey);

  Future<void> setDataOwnerUid(String uid) async {
    await _prefs!.setString(_dataOwnerKey, uid);
  }
}
