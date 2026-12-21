import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:nudgr/features/steps/step_streak.dart';
import 'package:nudgr/features/steps/steps_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/steps_service.dart';
import 'package:nudgr/features/steps/steps_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.nudgr.nudgr/step_counter');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('one damaged step record does not hide valid days', () async {
    SharedPreferences.setMockInitialValues({
      'step_history': '[{"date":"broken"},{"date":"2026-01-01","lastUpdated":"2026-01-01","stepCount":71,"hourly":[71,null]}]',
    });
    final service = StepsService.getInstance();
    await service.initialize();
    expect(service.getStepHistory().single.stepCount, 71);
    expect(service.getStepHistory().single.hourly, [71, 0]);
    await service.mergeCloudSteps({'2026-01-01': 90, '2026-01-02': 200});
    await service.mergeCloudSteps({'2026-01-01': 40, '2026-01-02': 100});
    expect(service.getStepHistory().map((day) => day.stepCount), [90, 200]);
    expect(service.getStepHistory().first.hourly, [71, 0]);
  });

  test(
    'tracking waits for Android and uses the same daily count as the shade',
    () async {
      SharedPreferences.setMockInitialValues({'step_daily_goal': 6000});
      await StepsService.getInstance().initialize();
      final starts = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'isSensorAvailable':
          case 'isActivityPermissionGranted':
            return true;
          case 'notificationVisible':
            return false;
          case 'startForegroundTracking':
            starts.add(call);
        }
        return null;
      });
      final provider = StepsProvider();
      addTearDown(() {
        provider.dispose();
        messenger.setMockMethodCallHandler(channel, null);
      });
      Future<void> reading(int steps, int counter) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            MethodCall('onDailySteps', [steps, counter]),
          ),
          (_) {},
        );
      }

      await provider.initialize();
      expect(starts.single.arguments['goal'], 6000);
      expect(provider.state.isTracking, isFalse);
      expect(provider.notificationVisible, isFalse);
      await reading(432, 80432);
      expect(provider.state.isTracking, isTrue);
      expect(provider.state.todaySteps, 432);
      expect(StepsService.getInstance().getTodayRecord()?.stepCount, 432);
      final before = StepsService.getInstance().getTodayRecord();
      await reading(432, 80432);
      expect(
        identical(before, StepsService.getInstance().getTodayRecord()),
        isTrue,
      );
      await provider.initialize();
      expect(starts.last.arguments['steps'], 432);
      await reading(433, 80901);
      expect(provider.state.todaySteps, 433);
      final prefs = await SharedPreferences.getInstance();
      final key = StepsService.getInstance().getTodayRecord()!.date;
      await prefs.setString('step_fg_date', key);
      await prefs.setInt('step_fg_steps', 480);
      await prefs.setInt('step_fg_last_counter', 80948);
      provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await provider.initialize();
      expect(starts.last.arguments['steps'], 480);
      expect(provider.state.todaySteps, 480);
      await reading(481, 80949);
      expect(provider.state.todaySteps, 481);
      await reading(475, 80943);
      expect(provider.state.todaySteps, 481);
    },
  );

  test('streak counts consecutive dates through today, with grace until the first step', () {
    final today = DateTime(2027, 1, 1);
    final days = {'2026-12-28', '2026-12-30', '2026-12-31'};
    expect(streakAt(days, today, today), 2);
    expect(streakAt(days, DateTime(2026, 12, 29), today), 0);
    expect(streakAt(days, DateTime(2026, 12, 30), today), 1);
    days.add('2027-01-01');
    expect(streakAt(days, today, today), 3);
    expect(streakAt(days, DateTime(2027, 1, 3), DateTime(2027, 1, 3)), 0);
  });
  for (final blocked in [false, true]) {
    testWidgets(
      'Steps requests once per denied visit, respects settings and starts on approval. Blocked: $blocked',
      (tester) async {
        SharedPreferences.setMockInitialValues({'step_fg_stopped': true});
        await StepsService.getInstance().initialize();
        var granted = false, canPrompt = true;
        int requests = 0, starts = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'isSensorAvailable':
            case 'notificationVisible':
              return true;
            case 'isActivityPermissionGranted':
              return granted;
            case 'activityPermissionBlocked':
              return !canPrompt;
            case 'requestActivityPermission':
              requests++;
              granted = requests == 2;
              return granted;
            case 'startForegroundTracking':
              starts++;
          }
          return null;
        });
        final provider = StepsProvider();
        addTearDown(() {
          provider.dispose();
          messenger.setMockMethodCallHandler(channel, null);
        });
        await provider.initialize();
        expect(requests, 0);
        Future<void> visit() async {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            ChangeNotifierProvider.value(
              value: provider,
              child: const MaterialApp(home: StepsScreen()),
            ),
          );
          await tester.pumpAndSettle();
        }

        await visit();
        expect(requests, 1);
        expect(starts, 0);
        provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(requests, 1);
        canPrompt = !blocked;
        await visit();
        if (blocked) {
          expect(find.text('Open settings'), findsOneWidget);
          await tester.tap(find.text('Not now'));
          await tester.pumpAndSettle();
          granted = true;
          provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
          await tester.pumpAndSettle();
        }
        expect(starts, greaterThan(0));
        await visit();
        expect(requests, blocked ? 1 : 2);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.text('Pause'), findsNothing);
        await tester.drag(find.byType(ListView), const Offset(0, -460));
        await tester.pumpAndSettle();
        expect(find.text('0-day streak'), findsOneWidget);
      },
    );
  }
}
