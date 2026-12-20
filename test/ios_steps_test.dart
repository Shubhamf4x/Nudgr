import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/steps_service.dart';
import 'package:nudgr/features/steps/steps_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'iOS resumes with absolute Core Motion counts and no foreground notification prompt',
    (tester) async {
      const channel = MethodChannel('com.nudgr.nudgr/step_counter');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      SharedPreferences.setMockInitialValues({});
      await StepsService.getInstance().initialize();
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'isSensorAvailable' || 'isActivityPermissionGranted' => true,
          _ => null,
        };
      });
      final provider = StepsProvider();
      try {
        await provider.initialize();
        final date = DateTime.now().toIso8601String().split('T').first;
        Future<void> reading(List<Object> data) async {
          await messenger.handlePlatformMessage(
            channel.name,
            channel.codec.encodeMethodCall(MethodCall('onDailySteps', data)),
            (_) {},
          );
          await tester.pump();
        }

        await reading([190, 190, date, 2]);
        provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();
        await reading([314, 314, date, 4]);
        await reading([190, 190, date, 2]);
        expect(provider.state.todaySteps, 314);
        expect(provider.state.history.single.activeMinutes, 4);
        expect(
          calls.where((name) => name == 'startForegroundTracking'),
          hasLength(2),
        );
        expect(calls, isNot(contains('notificationVisible')));
        expect(calls, isNot(contains('requestActivityPermission')));
      } finally {
        provider.dispose();
        messenger.setMockMethodCallHandler(channel, null);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
