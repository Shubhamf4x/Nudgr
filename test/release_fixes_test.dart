import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/auth_service.dart';
import 'package:nudgr/core/services/cloud_erase.dart';
import 'package:nudgr/core/services/database_service.dart';
import 'package:nudgr/core/services/sync_service.dart';
import 'package:nudgr/features/auth/auth_provider.dart';
import 'package:nudgr/features/auth/delete_account.dart';
import 'package:nudgr/features/calendar/calendar_provider.dart';
import 'package:nudgr/features/calendar/calendar_screen.dart';
import 'package:nudgr/features/focus/focus_provider.dart';
import 'package:nudgr/features/tasks/add_task_screen.dart';
import 'package:nudgr/shared/models/food_entry.dart';
import 'package:nudgr/shared/models/task_model.dart';
import 'package:nudgr/shared/models/user_model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

FoodEntry meal(String id, {String name = 'Soup', DateTime? at}) => FoodEntry(
  id: id,
  day: '2026-12-01',
  meal: Meal.lunch,
  name: name,
  protein: 5,
  carbs: 12,
  fat: 2,
  updatedAt: at,
);

class _RefusingSync extends SyncService {
  _RefusingSync(super.store, super.preferences) : super.withStore();
  @override
  Future<QuerySnapshot<Map<String, dynamic>>> readRecords(
    CollectionReference<Map<String, dynamic>> records,
  ) => records.id == 'food_entries'
      ? Future.error(
          FirebaseException(plugin: 'firestore', code: 'permission-denied'),
        )
      : super.readRecords(records);
}

class _Auth extends AuthProvider {
  _Auth({required this.google});
  final bool google;
  String? password;
  @override
  UserModel? get user => UserModel.fromJson({
    'id': 'a',
    'email': 'a@example.com',
    'displayName': 'A',
    'createdAt': '2026-01-01T00:00:00.000',
    'updatedAt': '2026-01-01T00:00:00.000',
    'lastSeen': '2026-01-01T00:00:00.000',
    'isGoogleAccount': google,
  });
  @override
  String? get error => 'That password is incorrect.';
  @override
  Future<bool> deleteAccount({String? password}) async {
    this.password = password;
    return false;
  }
}

void main() {
  final db = DatabaseService.getInstance();
  final day = DateTime(2026, 12, 1, 9);

  Future<void> fresh([Map<String, Object> values = const {}]) async {
    SharedPreferences.setMockInitialValues(values);
    await db.initialize();
  }

  Future<SyncService> connect(FirebaseFirestore cloud, String uid) async {
    final sync = SyncService.withStore(cloud, db.prefs);
    addTearDown(sync.dispose);
    await sync.setUser(uid, cloudEnabled: true);
    await sync.fullSync();
    return sync;
  }

  test(
    'meals and targets reach a second phone, with edits and removals',
    () async {
      final cloud = FakeFirebaseFirestore();
      final user = cloud.collection('users').doc('a');
      await user.set({'id': 'a'});
      await fresh({'nutrition_targets': '{"Energy":2000.0}'});
      await db.saveFoodDiary([meal('old'), meal('gone')]);
      var sync = await connect(cloud, 'a');
      expect(sync.lastSyncError, isNull);
      expect((await user.collection('food_entries').get()).docs, hasLength(2));

      await sync.clearUserData();
      await fresh();
      sync = await connect(cloud, 'a');
      expect(db.getFoodDiary().map((e) => e.id), {'old', 'gone'});
      expect(db.nutritionTargets, {'Energy': 2000.0});

      final edited = meal('old', name: 'Stew', at: day);
      await db.saveFoodEntry(edited);
      await sync.saveFoodToFirestore(edited);
      await db.deleteFoodEntry('gone');
      await sync.deleteFoodFromFirestore('gone');
      await db.saveNutritionTargets({'Fat': 60}, at: day.toIso8601String());
      await sync.saveTargetsToFirestore();
      await sync.fullSync();
      expect(sync.pendingCount, 0);

      await sync.clearUserData();
      await fresh({'nutrition_targets': '{"Energy":1500.0}'});
      await db.saveFoodDiary([meal('old'), meal('gone')]);
      sync = await connect(cloud, 'a');
      expect(db.getFoodDiary().single.name, 'Stew');
      expect(db.nutritionTargets, {'Fat': 60.0});
      await sync.clearUserData();
    },
  );

  test(
    'refused meal records stay on the phone and do not stop other sync',
    () async {
      final cloud = FakeFirebaseFirestore();
      final user = cloud.collection('users').doc('a');
      await user.set({'id': 'a'});
      await fresh();
      await db.saveFoodEntry(meal('kept'));
      await db.saveTask(
        TaskModel(
          id: 't',
          title: 't',
          userId: '',
          createdAt: day,
          updatedAt: day,
        ),
      );
      final sync = _RefusingSync(cloud, db.prefs);
      addTearDown(sync.dispose);
      var reloads = 0;
      final listener = sync.restored.listen((_) => reloads++);
      addTearDown(listener.cancel);
      await sync.setUser('a', cloudEnabled: true);
      await sync.fullSync();
      expect(reloads, greaterThan(0));
      expect(sync.lastSyncError, startsWith('Sync access denied'));
      expect(db.getFoodDiary().single.id, 'kept');
      expect((await user.collection('tasks').get()).docs, hasLength(1));
      await sync.clearUserData();
    },
  );

  test(
    'account erasure removes every cloud record and only its own claim',
    () async {
      final cloud = FakeFirebaseFirestore();
      for (final uid in ['a', 'b']) {
        final user = cloud.collection('users').doc(uid);
        await user.set({'id': uid, 'username': 'name$uid'});
        await cloud.collection('usernames').doc('name$uid').set({'uid': uid});
        for (final name in [...cloudCollections, 'playTrial']) {
          await user.collection(name).doc('access').set({'id': 'x'});
        }
      }
      for (var i = 0; i < 450; i++) {
        await cloud.doc('users/a/tasks/t$i').set({'id': 't$i'});
      }
      await eraseCloudAccount(cloud, 'a', username: 'nameb');
      expect((await cloud.doc('users/a').get()).exists, isFalse);
      expect((await cloud.doc('usernames/namea').get()).exists, isFalse);
      expect((await cloud.doc('usernames/nameb').get()).exists, isTrue);
      for (final name in [...cloudCollections, 'playTrial']) {
        expect((await cloud.collection('users/a/$name').get()).docs, isEmpty);
        expect(
          (await cloud.collection('users/b/$name').get()).docs,
          isNotEmpty,
        );
      }
    },
  );

  for (final google in [true, false]) {
    testWidgets(
      'deletion asks ${google ? 'Google' : 'for the password'} and shows errors',
      (tester) async {
        final auth = _Auth(google: google);
        addTearDown(auth.dispose);
        expect(auth.cloudSyncEnabled, isFalse);
        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => confirmAccountDeletion(context),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), google ? findsNothing : findsOneWidget);
        if (!google) {
          await tester.tap(find.text('Delete account'));
          await tester.pumpAndSettle();
          expect(auth.password, isNull);
          await tester.enterText(find.byType(TextField), 'secret');
          await tester.pump();
        }
        await tester.tap(find.text('Delete account'));
        await tester.pumpAndSettle();
        expect(auth.password, google ? '' : 'secret');
        expect(find.text('That password is incorrect.'), findsOneWidget);
      },
    );
  }

  test('a chosen name wins over the Google name', () {
    expect(AuthService.chosenName('Sam', 'Google Name'), 'Sam');
    for (final empty in [null, '', ' ', 'User']) {
      expect(AuthService.chosenName(empty, 'Google Name'), 'Google Name');
    }
  });

  group('focus timer', () {
    late DateTime now;
    late List<DateTime?> alerts;
    FocusProvider open() {
      final focus = FocusProvider(
        now: () => now,
        alert: (at, _) => alerts.add(at),
      );
      addTearDown(focus.dispose);
      return focus;
    }

    setUp(() async {
      now = day;
      alerts = [];
      await fresh();
    });

    test('durations and a running session survive closing the app', () async {
      final first = open()
        ..setDurations(focusDuration: 40, shortBreak: 7, longBreak: 20)
        ..start();
      expect(alerts, [day.add(const Duration(minutes: 40))]);
      first.pause();
      expect(alerts.last, isNull);
      first.resume();
      await Future<void>.delayed(Duration.zero);
      now = day.add(const Duration(minutes: 10));
      final second = open();
      await Future<void>.delayed(Duration.zero);
      expect(second.state.status, FocusStatus.running);
      expect(second.state.remainingSeconds, 30 * 60);
      expect(second.state.shortBreak, 7);
      expect(second.state.longBreak, 20);
      second.pause();
      now = day.add(const Duration(hours: 2));
      final third = open();
      await Future<void>.delayed(Duration.zero);
      expect(third.state.status, FocusStatus.paused);
      expect(third.state.remainingSeconds, 30 * 60);
    });

    test(
      'a session that ended while closed is saved at its real end',
      () async {
        open()
          ..setDurations(focusDuration: 25)
          ..start();
        await Future<void>.delayed(Duration.zero);
        now = day.add(const Duration(hours: 5));
        final reopened = open();
        await Future<void>.delayed(Duration.zero);
        expect(reopened.state.status, FocusStatus.idle);
        final saved = reopened.state.sessions.single;
        expect(saved.isCompleted, isTrue);
        expect(saved.actualDurationMinutes, 25);
        expect(saved.endTime, day.add(const Duration(minutes: 25)));
        expect(db.prefs.containsKey('focus_timer'), isFalse);
      },
    );

    test('damaged saved timers fall back to an idle timer', () async {
      for (final bad in ['{', '{"mode":"x"}', '{"mode":"focus"}', '[]']) {
        await db.prefs.setString('focus_timer', bad);
        expect(open().state.status, FocusStatus.idle);
      }
    });
  });

  testWidgets('dates and times can be removed and subtasks ticked', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await fresh();
    await tester.pumpWidget(
      MaterialApp(
        home: AddTaskScreen(
          existingTask: TaskModel(
            id: 't',
            title: 'Pack',
            userId: '',
            createdAt: day,
            updatedAt: day,
            dueDate: day,
            dueTime: day,
            subtasks: [SubTaskModel(id: 's', title: 'Socks', createdAt: day)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final box = find.byType(Checkbox);
    expect(tester.widget<Checkbox>(box).value, isFalse);
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(box).value, isTrue);
    await tester.tap(find.byTooltip('Remove time'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove time'), findsNothing);
    expect(find.byTooltip('Remove date'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove date'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove date'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('2027 festivals appear on their dates', (tester) async {
    await tester.binding.setSurfaceSize(const Size(350, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await fresh();
    final calendar = CalendarProvider()..focusOnDate(DateTime(2027, 10, 1));
    addTearDown(calendar.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: calendar,
        child: const MaterialApp(home: CalendarScreen()),
      ),
    );
    await tester.pumpAndSettle();
    for (final (name, date) in [('Dussehra', '9'), ('Diwali', '29')]) {
      final cell = find
          .ancestor(of: find.text(name), matching: find.byType(Column))
          .first;
      expect(
        find.descendant(of: cell, matching: find.text(date)),
        findsOneWidget,
      );
    }
  });

  test('older meal records without an edit time still load', () {
    final row = jsonDecode(
      '{"id":"1","day":"2026-12-01","meal":"lunch","name":"Soup","protein":5,"carbs":12,"fat":2}',
    );
    final entry = FoodEntry.fromJson(row as Map<String, dynamic>);
    expect(entry.updatedAt, isNull);
    expect(entry.toJson().containsKey('updatedAt'), isFalse);
  });
}
