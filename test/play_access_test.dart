import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/features/billing/play_access.dart';
import 'package:nudgr/features/billing/plan_screen.dart';
import 'package:provider/provider.dart';

class _Play extends ChangeNotifier implements PlayAccess {
  @override
  Access? access;
  @override
  bool get allowed => access?.allows(DateTime.now()) ?? false;

  bool pending = false;

  @override
  bool get renewalPending => pending;
  @override
  bool get canStartTrial => access?.kind == 'eligible';

  int trialsConfirmed = 0;
  @override
  Future<void> confirmTrial() async {
    trialsConfirmed++;
    update('trial');
  }

  @override
  bool get checking => false;
  @override
  bool get busy => false;
  @override
  bool get canBuy => access?.canChoosePlan == true && products.isNotEmpty;
  String? purchased;
  @override
  Future<void> buy(String id) async {
    purchased = id;
  }

  @override
  String? get message => null;
  @override
  final Map<String, Package> products = {};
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

void _addPlans(_Play play) {
  for (final entry in plans.entries) {
    final price = entry.value.$3;
    play.products[entry.key] = Package(
      entry.key,
      PackageType.custom,
      StoreProduct(entry.key, '', '', price.toDouble(), '₹$price', 'INR'),
      const PresentedOfferingContext('test', null, null),
    );
  }
}

void main() {
  test('only unpaid accounts may start checkout', () {
    final now = DateTime.now();
    for (final kind in [
      'eligible',
      'trial',
      'expired',
      'monthly',
      'yearly',
      'lifetime',
      'review',
    ]) {
      expect(
        Access(kind, now, null).canChoosePlan,
        ['eligible', 'trial', 'expired'].contains(kind),
      );
    }
  });

  for (final entry in plans.entries) {
    testWidgets(
      'trial upgrade to ${entry.key} requires explicit confirmation',
      (tester) async {
        final play = _Play()..update('trial');
        _addPlans(play);
        final end = play.access!.end;
        await tester.pumpWidget(
          ChangeNotifierProvider<PlayAccess>.value(
            value: play,
            child: const MaterialApp(home: PlanScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('7 days trial'), findsNothing);
        expect(find.textContaining('Free until'), findsOneWidget);
        final card = find.text(entry.value.$1);
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(play.purchased, isNull);
        final button = find.text('Upgrade with Google Play');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        expect(play.purchased, entry.key);
        expect(play.access!.end, end);
        expect(play.allowed, isTrue);
        play.update(entry.value.$2);
        await tester.pumpAndSettle();
        expect(button, findsNothing);
        expect(find.text(planLabel(play.access)), findsOneWidget);
      },
    );
  }

  test('a fresh device recognizes active plans even during a trial', () {
    final now = DateTime.utc(2026, 12, 23);
    final stamp = now.toIso8601String();
    for (final entry in plans.entries) {
      final lifetime = entry.key == 'nudgr_lifetime';
      final pro = EntitlementInfo(
        'nudgr_pro',
        true,
        false,
        stamp,
        stamp,
        entry.key,
        true,
        store: Store.playStore,
        productPlanIdentifier: lifetime ? null : entry.value.$2,
        expirationDate: lifetime
            ? null
            : now.add(const Duration(days: 5)).toIso8601String(),
      );
      final active = {'nudgr_pro': pro};
      final info = CustomerInfo(
        EntitlementInfos(active, active),
        {},
        [],
        [],
        [],
        stamp,
        'customer',
        {},
        stamp,
      );
      final access = Access.fromServer(
        accessRecord(info, trialStart: now),
        now,
      );
      expect(access.kind, entry.value.$2);
      expect(access.allows(now), isTrue);
    }
  });

  testWidgets('selecting a plan requires explicit checkout', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final play = _Play()..update('expired');
    _addPlans(play);
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayAccess>.value(
        value: play,
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.3),
            ),
            child: const PlanScreen(gate: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save 47%'), findsOneWidget);
    expect(find.text('Restore purchases'), findsNothing);
    expect(find.text('View and copy my records'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Monthly')).dy,
      lessThan(tester.getTopLeft(find.text('Yearly')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Yearly')).dy,
      lessThan(tester.getTopLeft(find.text('Lifetime')).dy),
    );
    await tester.pumpAndSettle();
    expect(play.purchased, isNull);
    await tester.ensureVisible(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    expect(play.purchased, 'nudgr_monthly');
    expect(tester.takeException(), isNull);
  });

  testWidgets('trial requires ₹0 confirmation and never triggers checkout', (
    tester,
  ) async {
    final play = _Play()..update('eligible');
    _addPlans(play);
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayAccess>.value(
        value: play,
        child: const MaterialApp(home: PlanScreen(gate: true)),
      ),
    );
    await tester.pumpAndSettle();
    final link = find.text('7 days trial');
    expect(find.textContaining('₹0 today'), findsOneWidget);
    expect(
      tester.getTopLeft(link).dy,
      greaterThan(tester.getBottomLeft(find.text('Lifetime')).dy),
    );
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('Total today'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(play.trialsConfirmed, 0);
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start for ₹0'));
    await tester.pumpAndSettle();
    expect(play.trialsConfirmed, 1);
    expect(play.purchased, isNull);
    expect(play.access!.kind, 'trial');
    play.update('expired');
    await tester.pumpAndSettle();
    expect(link, findsNothing);
  });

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
      final play = _Play()..update('eligible');
      _addPlans(play);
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
      final link = find.text('7 days trial');
      expect(link, findsOneWidget);
      expect(
        tester.widget<Text>(link).style!.decoration,
        TextDecoration.underline,
      );
      expect(
        tester.getTopLeft(link).dy,
        greaterThan(tester.getBottomLeft(find.text('Lifetime')).dy),
      );
      expect(find.textContaining('₹0 today'), findsOneWidget);
      expect(play.purchased, isNull);
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(play.trialsConfirmed, 0);
      expect(play.purchased, isNull);
      final confirm = find.text('Start for ₹0');
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(play.trialsConfirmed, 1);
      expect(play.access!.kind, 'trial');
      expect(play.purchased, isNull);
      expect(find.text('Private draft'), findsOneWidget);
      play.pending = true;
      play.update('trial');
      await tester.pumpAndSettle();
      expect(find.textContaining('previous Google Play trial'), findsOneWidget);
      expect(find.text('Private draft'), findsOneWidget);
      play.pending = false;
      play.update('expired');
      await tester.pumpAndSettle();
      expect(find.text('7 days trial'), findsNothing);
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
