import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/steps_service.dart';
import 'package:nudgr/features/steps/steps_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.nudgr.nudgr/step_counter');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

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
      await provider.pauseTracking();
      await reading(433, 80433);
      expect(provider.state.todaySteps, 432);
      await provider.initialize();
      expect(starts.length, 1);
      await provider.resumeTracking();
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
}
