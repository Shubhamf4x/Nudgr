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
    'focus completion waits for manual start, including after a full cycle',
    () async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseService.getInstance().initialize();
      var now = day;
      final focus = FocusProvider(now: () => now)
        ..setDurations(focusDuration: 1);
      addTearDown(focus.dispose);
      for (var count = 1; count <= 4; count++) {
        focus.start();
        now = now.add(const Duration(seconds: 60));
        focus.refresh();
        expect(focus.state.status, FocusStatus.idle);
        expect(focus.mode, FocusMode.focus);
        now = now.add(const Duration(minutes: 10));
        focus.refresh();
        expect(focus.state.completedSessions, count);
        expect(focus.state.totalFocusMinutes, count);
        expect(focus.state.currentSession, count % 4 + 1);
      }
    },
  );

  for (final mode in FocusMode.values) {
    test(
      'skip keeps ${mode.label} selected and never starts another timer',
      () {
        final focus = FocusProvider()..selectMode(mode);
        addTearDown(focus.dispose);
        for (final status in [
          FocusStatus.idle,
          FocusStatus.running,
          FocusStatus.paused,
        ]) {
          if (status != FocusStatus.idle) focus.start();
          if (status == FocusStatus.paused) focus.pause();
          focus.skip();
          expect(focus.mode, mode);
          expect(focus.state.status, FocusStatus.idle);
          expect(focus.state.currentSession, 1);
          expect(focus.state.sessions, isEmpty);
        }
      },
    );
  }

  test('breaks pause, resume and finish in the selected mode', () {
    var now = day;
    final focus = FocusProvider(now: () => now);
    addTearDown(focus.dispose);
    for (final mode in [FocusMode.shortBreak, FocusMode.longBreak]) {
      focus.selectMode(mode);
      focus.start();
      focus.pause();
      now = now.add(const Duration(minutes: 20));
      focus.resume();
      expect(focus.state.status, FocusStatus.breakTime);
      now = now.add(Duration(minutes: focus.minutes));
      focus.refresh();
      expect(focus.mode, mode);
      expect(focus.state.status, FocusStatus.idle);
      expect(focus.state.sessions, isEmpty);
    }
  });

  test('timer keeps the full minute count beyond an hour', () {
    expect(
      Helpers.formatTimer(const Duration(minutes: 90, seconds: 7)),
      '90:07',
    );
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
