import 'dart:typed_data';
import 'package:nudgr/core/utils/helpers.dart';

import 'package:nudgr/core/services/profile_photo.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:nudgr/core/services/sync_service.dart';
import 'package:nudgr/features/focus/focus_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nudgr/core/services/database_service.dart';
import 'package:nudgr/shared/models/task_model.dart';

void main() {
  final day = DateTime(2026, 11, 30);
  TaskModel task(String id) => TaskModel(
    id: id,
    title: id,
    userId: '',
    description: 'draft',
    createdAt: day,
    updatedAt: day,
    dueDate: day,
    dueTime: DateTime(2026, 11, 30, 9),
    isRecurring: true,
    recurrencePattern: 'daily',
  );
  test(
    'full sync restores, uploads, and respects a deletion across devices',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = DatabaseService.getInstance();
      await db.initialize();
      final cloud = FakeFirebaseFirestore();
      final user = cloud.collection('users').doc('A');
      await user.set({'id': 'A'});
      final remote = task('remote');
      await user.collection('tasks').doc('remote').set(remote.toJson());
      final sync = SyncService.withStore(
        cloud,
        await SharedPreferences.getInstance(),
      );
      addTearDown(sync.dispose);
      await db.saveTask(task('local'));
      await sync.setUser('A', cloudEnabled: true);
      await sync.fullSync();
      expect(sync.lastSyncError, isNull);
      expect(db.getTasks().map((t) => t.id), contains('remote'));
      expect(
        (await user.collection('tasks').doc('local').get()).exists,
        isTrue,
      );
      await sync.deleteTaskFromFirestore('remote');
      await sync.fullSync();
      expect(sync.lastSyncError, isNull);
      expect(db.getTasks().map((t) => t.id), isNot(contains('remote')));
      expect(
        (await user.collection('tombstones').doc('tasks~remote').get()).get(
          'id',
        ),
        'remote',
      );
      await ProfilePhoto.edit(Uint8List.fromList([1, 2, 3]));
      await sync.fullSync();
      expect(sync.lastSyncError, isNull);
      expect((await user.get()).data()?['customAvatar']['jpeg'], 'AQID');
      await db.prefs.remove(ProfilePhoto.key);
      await sync.fullSync();
      expect(ProfilePhoto.record?['jpeg'], 'AQID');
      expect(ProfilePhoto.record?['pending'], false);
      await ProfilePhoto.edit(null);
      await sync.fullSync();
      expect((await user.get()).data()?['customAvatar']['jpeg'], isNull);
      await sync.setUser('B', cloudEnabled: false);
      await sync.saveTaskToFirestore(task('email-only'));
      expect(sync.pendingCount, 0);
    },
  );
  test(
    'focus completion starts a timed break and pause keeps its phase',
    () async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseService.getInstance().initialize();
      var now = day;
      final focus = FocusProvider(now: () => now)
        ..setDurations(focusDuration: 1, shortBreak: 2);
      addTearDown(focus.dispose);
      focus.start();
      now = now.add(const Duration(seconds: 65));
      focus.refresh();
      expect(focus.state.status, FocusStatus.breakTime);
      expect(focus.state.remainingSeconds, 115);
      focus.pause();
      now = now.add(const Duration(minutes: 2));
      focus.resume();
      expect(focus.state.status, FocusStatus.breakTime);
      now = now.add(const Duration(seconds: 115));
      focus.refresh();
      expect(focus.state.status, FocusStatus.idle);
      expect(focus.state.sessions.length, 1);
    },
  );
  test('long breaks keep their duration across pause and skip', () {
    final focus = FocusProvider();
    addTearDown(focus.dispose);
    focus.selectMode(FocusMode.longBreak);
    focus.setDurations(longBreak: 18);
    focus.start();
    expect(focus.state.remainingSeconds, 1080);
    focus.pause();
    focus.selectMode(FocusMode.shortBreak);
    expect(focus.mode, FocusMode.longBreak);
    focus.resume();
    focus.skip();
    expect(focus.mode, FocusMode.focus);
    expect(focus.state.sessions, isEmpty);
    expect(focus.state.currentSession, 1);
  });

  test('timer keeps the full minute count beyond an hour', () {
    expect(Helpers.formatTimer(const Duration(minutes: 90, seconds: 7)), '90:07');
  });

  test('recurring due alert moves to the next calendar day', () {
    final next = task('x').nextOccurrence('next')!;
    expect(next.dueTime, DateTime(2026, 12, 1, 9));
    expect(next.dueDate, DateTime(2026, 12, 1));
  });
  test('explicitly cleared nullable fields remain cleared', () {
    expect(task('x').copyWith(description: null).description, isNull);
    expect(task('x').copyWith().description, 'draft');
  });
  test('concurrent saves survive a switch away and back', () async {
    SharedPreferences.setMockInitialValues({});
    final db = DatabaseService.getInstance();
    await db.initialize();
    await db.activateOwner('A', null);
    await Future.wait([db.saveTask(task('one')), db.saveTask(task('two'))]);
    await db.activateOwner('B', 'A');
    expect(db.getTasks(), isEmpty);
    await db.saveTask(task('three'));
    await db.activateOwner('A', 'B');
    expect(db.getTasks().map((t) => t.id), unorderedEquals(['one', 'two']));
  });
}
