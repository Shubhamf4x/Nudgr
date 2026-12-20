import 'package:flutter/material.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/features/billing/play_access.dart';
import 'package:nudgr/features/billing/plan_screen.dart';
import 'package:provider/provider.dart';

class _Play extends ChangeNotifier implements PlayAccess {
  @override
  Access? access;
  @override
  bool get allowed => access?.allows(DateTime.now()) ?? false;
  @override
  bool get showTrial => access?.kind == 'trial';
  @override
  bool get checking => false;
  @override
  bool get busy => false;
  @override
  bool get canBuy => false;
  @override
  String? get message => null;
  @override
  Map<String, ProductDetails> get products => const {};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  void update(String kind) {
    access = Access(
      kind,
      DateTime.now(),
      DateTime.now().add(const Duration(days: 7)),
    );
    notifyListeners();
  }
}

void main() {
  test('GitHub defaults to free and Indian prices match the catalog', () {
    expect(playEdition, isFalse);
    expect(plans.values.map((p) => p.$3), [79, 499, 999]);
  });
  test(
    'server duration is independent of local clock offset and capped offline',
    () {
      final local = DateTime.utc(2027);
      final trial = Access.fromServer({
        'kind': 'trial',
        'now': 5000,
        'until': 6000,
      }, local);
      expect(trial.allows(local), isTrue);
      expect(trial.allows(local.subtract(const Duration(seconds: 1))), isFalse);
      expect(trial.allows(local.add(const Duration(seconds: 1))), isFalse);
      final paid = Access.fromServer({
        'kind': 'lifetime',
        'now': 5000,
        'until': null,
      }, local);
      expect(paid.allows(local.add(const Duration(hours: 24))), isFalse);
      expect(
        () => Access.fromServer({'kind': 'yearly', 'until': null}, local),
        throwsFormatException,
      );
    },
  );
  testWidgets(
    'trial, expiry and restored access preserve the app beneath the gate',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final play = _Play()..update('trial');
      await tester.pumpWidget(
        ChangeNotifierProvider<PlayAccess>.value(
          value: play,
          child: MaterialApp(
            builder: (context, child) => AccessGate(child: child!),
            home: const Scaffold(body: Text('Private draft')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Continue free'), findsOneWidget);
      expect(find.text('Private draft'), findsNothing);
      play.update('monthly');
      await tester.pumpAndSettle();
      expect(find.text('Private draft'), findsOneWidget);
      play.update('expired');
      await tester.pumpAndSettle();
      expect(find.text('Private draft'), findsNothing);
      for (final plan in plans.values) {
        expect(find.text(plan.$1), findsOneWidget);
      }
      play.update('lifetime');
      await tester.pumpAndSettle();
      expect(find.text('Private draft'), findsOneWidget);
    },
  );
}
