import 'dart:async';
import 'dart:io';

import 'profile_photo.dart';

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show protected;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/task_model.dart';
import '../../shared/models/note_model.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/focus_session_model.dart';
import '../../shared/models/food_entry.dart';
import 'database_service.dart';
import 'auth_service.dart';
import 'steps_service.dart';

enum SyncStatus { idle, syncing, error, offline }

enum SyncOperation { update, delete }

class SyncQueueItem {
  final String id;
  final String collection;
  final String documentId;
  final SyncOperation operation;
  final Map<String, dynamic>? data;
  final DateTime timestamp;

  SyncQueueItem({
    required this.id,
    required this.collection,
    required this.documentId,
    required this.operation,
    this.data,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'collection': collection,
    'documentId': documentId,
    'operation': operation.name,
    'data': data,
    'timestamp': timestamp.toIso8601String(),
  };

  factory SyncQueueItem.fromJson(Map<String, dynamic> json) => SyncQueueItem(
    id: json['id'] as String,
    collection: json['collection'] as String,
    documentId: json['documentId'] as String,
    operation: SyncOperation.values.firstWhere(
      (e) => e.name == json['operation'],
      orElse: () => SyncOperation.update,
    ),
    data: json['data'] as Map<String, dynamic>?,
    timestamp: DateTime.parse(json['timestamp'] as String),
  );
}

class SyncService {
  static SyncService? _instance;
  SharedPreferences? _prefs;
  final DatabaseService _db = DatabaseService.getInstance();
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  String? _currentUserId;
  bool _cloudEnabled = false;
  SyncStatus _status = SyncStatus.idle;
  DateTime? _lastSyncTime;
  String? _lastSyncError;
  int _pendingCount = 0;
  bool _isSyncing = false;
  bool _isOnline = true;
  final FirebaseFirestore? _store;
  FirebaseFirestore get _firestore => _store ?? FirebaseFirestore.instance;
  SyncService._() : _store = null;
  SyncService.withStore(FirebaseFirestore store, SharedPreferences preferences)
    : _store = store {
    _prefs = preferences;
  }

  static SyncService getInstance() {
    _instance ??= SyncService._();
    return _instance!;
  }

  SyncStatus get status => _status;
  DateTime? get lastSyncTime => _lastSyncTime;
  String? get lastSyncError => _lastSyncError;
  int get pendingCount => _pendingCount;
  bool get isOnline => _isOnline;
  bool get isSyncing => _isSyncing;
  bool get cloudEnabled => _cloudEnabled;

  bool get _canSync => _cloudEnabled && _currentUserId != null && _isOnline;

  final _queue = <SyncQueueItem>{};
  Future<void>? _worker;
  Timer? _retry;
  int _retrySeconds = 2;
  bool _restore = false;
  final _changes = StreamController<void>.broadcast();
  Stream<void> get restored => _changes.stream;
  String _key(String uid) => 'sync_queue:$uid';

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    _isOnline = !(await _connectivity.checkConnectivity()).contains(
      ConnectivityResult.none,
    );
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      results,
    ) {
      final online = results.any((r) => r != ConnectivityResult.none);
      final reconnect = online && !_isOnline;
      _isOnline = online;
      if (reconnect) unawaited(fullSync());
    });
  }

  Future<void> clearUserData() async {
    _currentUserId = null;
    _cloudEnabled = false;
    _retry?.cancel();
    _restore = false;
    await _worker;
    _queue.clear();
    _pendingCount = 0;
    _lastSyncTime = null;
    _lastSyncError = null;
    _status = SyncStatus.idle;
  }

  Future<void> setUser(String uid, {required bool cloudEnabled}) async {
    await clearUserData();
    if (!cloudEnabled) return;
    final prefs = _prefs!;
    final raw = prefs.getString(_key(uid));
    if (raw != null) {
      _queue.addAll(
        (jsonDecode(raw) as List).map(
          (e) => SyncQueueItem.fromJson(e as Map<String, dynamic>),
        ),
      );
    }
    _pendingCount = _queue.length;
    _lastSyncTime = DateTime.tryParse(prefs.getString('last_sync:$uid') ?? '');
    _currentUserId = uid;
    _cloudEnabled = true;
    _retrySeconds = 2;
    unawaited(fullSync());
  }

  Future<void> _persist(String uid) async {
    _pendingCount = _queue.length;
    if (!await _prefs!.setString(
      _key(uid),
      jsonEncode(_queue.map((i) => i.toJson()).toList()),
    )) {
      throw StateError('Could not persist pending changes');
    }
  }

  Future<void> _enqueue(
    String collection,
    String id,
    Map<String, dynamic>? data,
  ) => _enqueueRecords(collection, {id}, data);

  Future<void> _enqueueRecords(
    String collection,
    Set<String> ids,
    Map<String, dynamic>? data,
  ) async {
    final uid = _currentUserId;
    if (uid == null || !_cloudEnabled) return;
    _queue.removeWhere(
      (q) => q.collection == collection && ids.contains(q.documentId),
    );
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    _queue.addAll(
      ids.map(
        (id) => SyncQueueItem(
          id: '$timestamp:$id',
          collection: collection,
          documentId: id,
          operation: data == null ? SyncOperation.delete : SyncOperation.update,
          data: data,
        ),
      ),
    );
    await _persist(uid);
    if (uid == _currentUserId) unawaited(_startWorker());
  }

  Future<void> _queueMissing(
    String uid,
    String name,
    Iterable<Map<String, dynamic>> records,
  ) async {
    if (uid != _currentUserId) return;
    final pending = {
      for (final q in _queue)
        if (q.collection == name) q.documentId: q,
    };
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    var changed = false;
    for (final row in records) {
      final id = row['id'] as String;
      final queued = pending[id];
      if (queued != null) {
        if (name != 'steps' ||
            queued.operation == SyncOperation.delete ||
            (queued.data?['stepCount'] as int? ?? 0) >=
                (row['stepCount'] as int)) {
          continue;
        }
        _queue.remove(queued);
      }
      changed = true;
      _queue.add(
        SyncQueueItem(
          id: '$timestamp:$id',
          collection: name,
          documentId: id,
          operation: SyncOperation.update,
          data: row,
        ),
      );
    }
    if (changed) await _persist(uid);
  }

  Future<void> fullSync() {
    _restore = true;
    return _startWorker();
  }

  Future<void> _startWorker() {
    if (!_canSync) return Future.value();
    return _worker ??= _run(_currentUserId!).whenComplete(() {
      _worker = null;
      if (_canSync &&
          _status == SyncStatus.idle &&
          (_restore || _queue.isNotEmpty)) {
        unawaited(_startWorker());
      }
    });
  }

  Future<void> _run(String uid) async {
    final user = _firestore.collection('users').doc(uid);
    _isSyncing = true;
    _status = SyncStatus.syncing;
    try {
      do {
        Object? failure;
        if (_restore) {
          _restore = false;
          failure = await _pull(user);
        }
        for (final item in List.of(_queue)) {
          if (_currentUserId != uid || !_isOnline) return;
          if (!_queue.contains(item)) continue;
          try {
            await _push(user, item);
            if (_currentUserId != uid) return;
            _queue.remove(item);
          } catch (e) {
            failure = e;
          }
        }
        if (_currentUserId != uid) return;
        await _persist(uid);
        if (failure != null) throw failure;
      } while (_currentUserId == uid &&
          _isOnline &&
          (_restore || _queue.isNotEmpty));
      if (_currentUserId != uid || !_isOnline) return;
      _retry?.cancel();
      _lastSyncTime = DateTime.now();
      _lastSyncError = null;
      _retrySeconds = 2;
      _status = SyncStatus.idle;
      await _prefs!.setString(
        'last_sync:$uid',
        _lastSyncTime!.toIso8601String(),
      );
    } catch (e) {
      if (_currentUserId != uid) return;
      _status = SyncStatus.error;
      _lastSyncError = e is FirebaseException && e.code == 'permission-denied'
          ? 'Sync access denied. Your changes are retained. Check your account.'
          : 'Sync incomplete. Your changes are retained. Retrying automatically.';
      _restore = true;
      _retry?.cancel();
      _retry = Timer(Duration(seconds: _retrySeconds), () {
        if (_currentUserId == uid) unawaited(_startWorker());
      });
      _retrySeconds = (_retrySeconds * 2).clamp(2, 300);
    } finally {
      _isSyncing = false;
    }
  }

  DateTime _revision(Map<String, dynamic> data) =>
      DateTime.tryParse('${data['updatedAt'] ?? data['createdAt']}') ??
      DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> _push(
    DocumentReference<Map<String, dynamic>> user,
    SyncQueueItem item,
  ) async {
    final db = _firestore;
    final ref = user.collection(item.collection).doc(item.documentId);
    final marker = user
        .collection('tombstones')
        .doc('${item.collection}~${item.documentId}');
    if (item.operation == SyncOperation.delete) {
      final batch = db.batch();
      batch.delete(ref);
      batch.set(marker, {
        'id': item.documentId,
        'type': item.collection,
        'userId': user.id,
        'at': item.timestamp.toUtc().toIso8601String(),
      });
      await batch.commit();
      return;
    }
    final data = {...?item.data, 'userId': user.id, 'id': item.documentId}
      ..remove('isSynced');
    await db.runTransaction((tx) async {
      if ((await tx.get(marker)).exists) {
        _restore = true;
        return;
      }
      final old = (await tx.get(ref)).data();
      if (old != null &&
          (item.collection == 'steps'
              ? (old['stepCount'] as int) > (data['stepCount'] as int)
              : _revision(old).isAfter(_revision(data)))) {
        _restore = true;
        return;
      }
      final payload = Map<String, dynamic>.from(data);
      if (old != null) payload.remove('createdAt');
      tx.set(ref, payload, SetOptions(merge: true));
    });
  }

  @protected
  Future<QuerySnapshot<Map<String, dynamic>>> readRecords(
    CollectionReference<Map<String, dynamic>> records,
  ) => records.get(const GetOptions(source: Source.server));

  Future<Object?> _pull(DocumentReference<Map<String, dynamic>> user) async {
    const server = GetOptions(source: Source.server);
    final markers = await user.collection('tombstones').get(server);
    if (user.id != _currentUserId) return null;
    final deleted = <String, Set<String>>{};
    for (final doc in markers.docs) {
      final type = doc.data()['type'] as String;
      final id = doc.id.startsWith('$type~')
          ? doc.id.substring(type.length + 1)
          : doc.data()['id'] as String;
      (deleted[type] ??= {}).add(id);
    }
    Future<void> merge<T>(
      String name,
      List<T> Function() read,
      Map<String, dynamic> Function(T) encode,
      T Function(Map<String, dynamic>) decode,
      Future<void> Function(List<T>) save,
    ) async {
      if (_currentUserId != user.id) return;
      final remote = await readRecords(user.collection(name));
      if (_currentUserId != user.id) return;
      final local = {for (final e in read()) encode(e)['id'] as String: e};
      final missing = local.keys.toSet();
      final removed = {
        ...?deleted[name],
        for (final q in _queue)
          if (q.collection == name && q.operation == SyncOperation.delete)
            q.documentId,
      };
      final upload = <Map<String, dynamic>>[];
      for (final doc in remote.docs) {
        missing.remove(doc.id);
        final existing = local[doc.id];
        if (removed.contains(doc.id)) continue;
        if (existing != null &&
            !(existing is CategoryModel &&
                existing.userId.isEmpty &&
                existing.createdAt == existing.updatedAt &&
                const {
                  'work',
                  'study',
                  'personal',
                  'fitness',
                }.contains(existing.id) &&
                !_queue.any(
                  (q) => q.collection == name && q.documentId == doc.id,
                )) &&
            _revision(encode(existing)).isAfter(_revision(doc.data()))) {
          upload.add(encode(existing));
        } else {
          local[doc.id] = decode({
            ...doc.data(),
            'id': doc.id,
            'isSynced': true,
          });
        }
      }
      for (final id in removed) {
        local.remove(id);
        missing.remove(id);
      }
      upload.addAll(missing.map((id) => encode(local[id] as T)));
      await save(local.values.toList());
      await _queueMissing(user.id, name, upload);
    }

    await merge(
      'tasks',
      _db.getTasks,
      (t) => t.toJson(),
      TaskModel.fromJson,
      _db.saveTasks,
    );
    await merge(
      'notes',
      _db.getNotes,
      (t) => t.toJson(),
      NoteModel.fromJson,
      _db.saveNotes,
    );
    await merge(
      'categories',
      _db.getCategories,
      (t) => t.toJson(),
      CategoryModel.fromJson,
      _db.saveCategories,
    );
    await merge(
      'focus_sessions',
      _db.getFocusSessions,
      (t) => t.toJson(),
      FocusSessionModel.fromJson,
      _db.saveFocusSessions,
    );
    if (user.id != _currentUserId) return null;
    final days = await user.collection('steps').get(server);
    if (user.id != _currentUserId) return null;
    final cloudDays = <String, int>{};
    for (final day in days.docs) {
      final count = day.data()['stepCount'];
      if (count is int && count >= 0 && count <= 1000000) {
        cloudDays[day.id] = count;
      }
    }
    final steps = StepsService.getInstance();
    await steps.mergeCloudSteps(cloudDays);
    if (user.id != _currentUserId) return null;
    await _queueMissing(user.id, 'steps', [
      for (final day in steps.getStepHistory())
        if (day.stepCount > (cloudDays[day.date] ?? 0))
          {'id': day.date, 'date': day.date, 'stepCount': day.stepCount},
    ]);
    if (user.id != _currentUserId) return null;
    final profile = (await user.get(server)).data();
    if (user.id != _currentUserId) return null;
    if (profile != null) AuthService.getInstance().mergeCloudProfile(profile);
    await _syncPhoto(user, profile);
    if (user.id != _currentUserId) return null;
    Object? denied;
    try {
      await merge(
        'food_entries',
        _db.getFoodDiary,
        (e) => e.toJson(),
        FoodEntry.fromJson,
        _db.saveFoodDiary,
      );
      await merge<Map<String, dynamic>>(
        'nutrition',
        _db.getTargetRecords,
        (row) => row,
        (row) => row..remove('isSynced'),
        _db.saveTargetRecords,
      );
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      denied = e;
    }
    if (user.id == _currentUserId) _changes.add(null);
    return denied;
  }

  Future<void> _syncPhoto(
    DocumentReference<Map<String, dynamic>> user,
    Map<String, dynamic>? profile,
  ) async {
    final uid = user.id;
    final owner = AuthService.getInstance().currentUser;
    if (uid != _currentUserId || (owner != null && owner.id != uid)) return;
    var local = ProfilePhoto.record;
    final remote = ProfilePhoto.cloudRecord(profile?['customAvatar']);
    if (local == null && profile?['customAvatar'] == null) {
      final path = _prefs!.getString('profile_image_path');
      if (path != null) {
        final file = File(path);
        if (await file.exists() &&
            await file.length() <= ProfilePhoto.maxBytes) {
          final bytes = await file.readAsBytes();
          if (uid != _currentUserId) return;
          if (ProfilePhoto.isJpeg(bytes) && ProfilePhoto.record == null) {
            try {
              await ProfilePhoto.edit(bytes);
            } on Exception {
              return;
            }
          }
        }
      }
      local = ProfilePhoto.record;
    }
    if (uid != _currentUserId) return;
    if (local?['pending'] == true || profile == null) {
      final revision = local?['revision'];
      final avatar = local == null
          ? null
          : {'revision': revision, 'jpeg': local['jpeg']};
      final accepted = await _firestore.runTransaction((tx) async {
        final doc = await tx.get(user);
        final previous = ProfilePhoto.cloudRecord(doc.data()?['customAvatar']);
        if (avatar != null &&
            previous != null &&
            (previous['revision'] as String).compareTo(revision as String) >
                0) {
          return previous;
        }
        final data = doc.exists
            ? <String, dynamic>{}
            : ({...?owner?.toJson()}..remove('preferences'));
        if (!doc.exists && data.isEmpty) {
          if (avatar == null) return previous;
          throw StateError('Sign in again to restore your Google profile.');
        }
        if (!doc.exists) {
          data['username'] ??= '';
          if ((data['displayName'] as String? ?? '').trim().isEmpty) {
            data['displayName'] = 'User';
          }
        }
        if (avatar != null) data['customAvatar'] = avatar;
        if (data.isNotEmpty) tx.set(user, data, SetOptions(merge: true));
        return avatar ?? previous;
      });
      if (accepted != null &&
          uid == _currentUserId &&
          ProfilePhoto.record?['revision'] == revision) {
        await ProfilePhoto.write({...accepted, 'pending': false});
      }
    } else if (remote != null && remote['revision'] != local?['revision']) {
      await ProfilePhoto.write({...remote, 'pending': false});
    }
  }

  Future<void> saveStepDayToFirestore(String date, int count) =>
      _enqueue('steps', date, {'date': date, 'stepCount': count});
  Future<void> saveTaskToFirestore(TaskModel value) =>
      _enqueue('tasks', value.id, value.toJson());
  Future<void> deleteTaskFromFirestore(String id) =>
      _enqueue('tasks', id, null);
  Future<void> saveNoteToFirestore(NoteModel value) =>
      _enqueue('notes', value.id, value.toJson());
  Future<void> deleteNoteFromFirestore(String id) =>
      _enqueue('notes', id, null);
  Future<void> saveCategoryToFirestore(CategoryModel value) =>
      _enqueue('categories', value.id, value.toJson());
  Future<void> deleteCategoryFromFirestore(String id) =>
      _enqueue('categories', id, null);
  Future<void> saveFocusSessionToFirestore(FocusSessionModel value) =>
      _enqueue('focus_sessions', value.id, value.toJson());
  Future<void> deleteFocusSessionsFromFirestore(Set<String> ids) =>
      _enqueueRecords('focus_sessions', ids, null);
  Future<void> saveFoodToFirestore(FoodEntry value) =>
      _enqueue('food_entries', value.id, value.toJson());
  Future<void> deleteFoodFromFirestore(String id) =>
      _enqueue('food_entries', id, null);
  Future<void> saveTargetsToFirestore() async {
    for (final row in _db.getTargetRecords()) {
      await _enqueue('nutrition', 'targets', row);
    }
  }

  void dispose() {
    _retry?.cancel();
    _connectivitySubscription?.cancel();
  }
}
