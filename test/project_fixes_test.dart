import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:nudgr/features/focus/focus_screen.dart';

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
    'restore preserves a queued deletion and batches missing tasks',
    () async {
      final pending = SyncQueueItem(
        id: 'old',
        collection: 'tasks',
        documentId: 'removed',
        operation: SyncOperation.delete,
      );
      SharedPreferences.setMockInitialValues({
        'sync_queue:batch': jsonEncode([
          {...pending.toJson(), 'retryCount': 2},
        ]),
      });
      final db = DatabaseService.getInstance();
      await db.initialize();
      await db.saveTasks([
        task('removed'),
        for (var i = 0; i < 40; i++) task('task$i'),
      ]);
      final cloud = FakeFirebaseFirestore();
      final user = cloud.collection('users').doc('batch');
      await user.set({'id': 'batch'});
      final sync = SyncService.withStore(cloud, db.prefs);
      addTearDown(sync.dispose);
      await sync.setUser('batch', cloudEnabled: true);
      await sync.fullSync();
      expect(sync.lastSyncError, isNull);
      expect(sync.pendingCount, 0);
      expect((await user.collection('tasks').get()).docs.length, 40);
      expect(
        (await user.collection('tasks').doc('removed').get()).exists,
        isFalse,
      );
      expect(
        (await user.collection('tombstones').doc('tasks~removed').get()).exists,
        isTrue,
      );
    },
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
      await ProfilePhoto.edit(File('test/avatar.jpg').readAsBytesSync());
      await sync.fullSync();
      expect(sync.lastSyncError, isNull);
      expect(
        (await user.get()).data()?['customAvatar']['jpeg'],
        base64Encode(File('test/avatar.jpg').readAsBytesSync()),
      );
      await db.prefs.remove(ProfilePhoto.key);
      await sync.fullSync();
      expect(
        ProfilePhoto.record?['jpeg'],
        base64Encode(File('test/avatar.jpg').readAsBytesSync()),
      );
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
        expect(
          focus.state.sessions.fold<int>(
            0,
            (sum, s) => sum + s.actualDurationMinutes,
          ),
          count,
        );
        expect(focus.state.currentSession, count);
      }
    },
  );

  test(
    'reset clears all focus logs across reload and sync, while skip keeps them',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = DatabaseService.getInstance();
      await db.initialize();
      final cloud = FakeFirebaseFirestore();
      final user = cloud.collection('users').doc('A');
      await user.set({'id': 'A'});
      final sync = SyncService.withStore(
        cloud,
        await SharedPreferences.getInstance(),
      );
      addTearDown(sync.dispose);
      await db.saveTask(task('keep'));
      await sync.setUser('A', cloudEnabled: true);
      await sync.fullSync();
      var now = day;
      final focus = FocusProvider(now: () => now, sync: sync)
        ..setDurations(focusDuration: 2);
      addTearDown(focus.dispose);
      for (var i = 0; i < 11; i++) {
        focus.start();
        now = now.add(const Duration(minutes: 2));
        focus.refresh();
      }
      focus.start();
      now = now.add(const Duration(minutes: 1));
      focus.skip();
      expect(focus.state.sessions.last.isCompleted, isFalse);
      expect(focus.state.currentSession, 3);
      await sync.fullSync();
      final logs = user.collection('focus_sessions');
      expect((await logs.get()).docs, hasLength(12));
      focus.selectMode(FocusMode.shortBreak);
      focus.start();
      await focus.resetHistory();
      now = now.add(const Duration(hours: 1));
      focus.refresh();
      expect(focus.mode, FocusMode.focus);
      expect(focus.state.status, FocusStatus.idle);
      expect(focus.minutes, 2);
      expect(focus.state.sessions, isEmpty);
      await sync.fullSync();
      await sync.fullSync();
      expect(sync.lastSyncError, isNull);
      expect((await logs.get()).docs, isEmpty);
      expect(db.getTasks().single.id, 'keep');
      await focus.loadData();
      expect(focus.state.currentSession, 0);
      expect(focus.state.sessions, isEmpty);
      focus.start();
      now = now.add(const Duration(minutes: 2));
      focus.refresh();
      expect(focus.state.sessions.single.sessionNumber, 1);
      expect(focus.state.currentSession, 1);
      await sync.fullSync();
    },
  );

  testWidgets('reset requires confirmation and cancel preserves the timer', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.getInstance().initialize();
    var now = day;
    final focus = FocusProvider(now: () => now)..setDurations(focusDuration: 1);
    addTearDown(focus.dispose);
    focus.start();
    now = now.add(const Duration(minutes: 1));
    focus.refresh();
    focus.start();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: focus,
        child: const MaterialApp(home: FocusScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final reset = find.text('Reset');
    await tester.ensureVisible(reset);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(focus.state.status, FocusStatus.running);
    expect(focus.state.sessions, hasLength(1));
    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear history'));
    await tester.pumpAndSettle();
    expect(find.text('0 / 4'), findsOneWidget);
    expect(focus.state.status, FocusStatus.idle);
    expect(focus.state.sessions, isEmpty);
  });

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
          expect(focus.state.currentSession, 0);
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
