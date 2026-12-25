import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/features/billing/play_access.dart';
import 'package:nudgr/features/billing/trial_server.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

final start = DateTime.utc(2027, 1, 1);
final deadline = start.add(const Duration(days: 7));

CustomerInfo response(
  DateTime now, {
  String? product,
  String? base,
  PeriodType period = PeriodType.normal,
  DateTime? until,
  VerificationResult verification = VerificationResult.verified,
  bool renews = true,
}) {
  final date = now.toIso8601String();
  final active = <String, EntitlementInfo>{
    if (product != null)
      'nudgr_pro': EntitlementInfo(
        'nudgr_pro',
        true,
        renews,
        date,
        date,
        product,
        true,
        expirationDate: until?.toIso8601String(),
        productPlanIdentifier: base,
        store: Store.playStore,
        periodType: period,
        verification: verification,
      ),
  };
  return CustomerInfo(
    EntitlementInfos(active, active, verification: verification),
    {},
    [],
    [],
    [],
    date,
    'customer',
    {},
    date,
  );
}

void main() {
  test(
    'server-issued review access expires and leaves ordinary trials unchanged',
    () async {
      final db = FakeFirebaseFirestore();
      final grant = deadline.add(const Duration(days: 365));
      final ordinary = await billingAccount(db, 'other');
      expect(ordinary.reviewUntil, isNull);
      await db.doc('users/demo/playTrial/access').set({
        'customer': 'demo',
        'startedAt': Timestamp.fromDate(start),
        'reviewUntil': Timestamp.fromDate(grant),
      });
      final demo = await billingAccount(db, 'demo');
      expect(
        accessRecord(response(deadline), reviewUntil: demo.reviewUntil)['kind'],
        'review',
      );
      expect(
        accessRecord(response(grant), reviewUntil: demo.reviewUntil)['kind'],
        'eligible',
      );
      expect(
        accessRecord(
          response(deadline),
          reviewUntil: ordinary.reviewUntil,
        )['kind'],
        'eligible',
      );
    },
  );
  test('reinstall reuses the customer and first timestamp, other accounts are separate', () async {
    final db = FakeFirebaseFirestore();
    final trial = await billingAccount(db, 'first');
    expect(await billingAccount(db, 'first'), trial);
    expect((await billingAccount(db, 'other')).customer, isNot(trial.customer));
  });

  test('a trial confirmed in an earlier build is still honored', () async {
    final db = FakeFirebaseFirestore();
    await billingAccount(db, 'a');
    expect(await confirmedTrial(db, 'a'), isNull);
    await db.doc('users/a/playTrial/confirmed').set({
      'startedAt': Timestamp.fromDate(start),
    });
    expect(await confirmedTrial(db, 'a'), start);
    expect(await confirmedTrial(db, 'b'), isNull);
  });
  test('a trial started in Nudgr keeps its first start time', () async {
    final db = FakeFirebaseFirestore();
    final first = await confirmedTrial(db, 'a', activate: true);
    expect(first, isNotNull);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(await confirmedTrial(db, 'a', activate: true), first);
    expect(await confirmedTrial(db, 'b'), isNull);
  });
  test('a Google Play trial stays a trial after its renewal is canceled', () {
    CustomerInfo trial(DateTime now, {bool renews = true}) => response(
      now,
      product: 'nudgr_monthly',
      base: 'monthly',
      period: PeriodType.trial,
      until: deadline,
      renews: renews,
    );
    final renewing = accessRecord(trial(start));
    expect(renewing['kind'], 'trial');
    expect(renewing['renews'], isTrue);
    expect(Access.fromServer(renewing, start).renews, isTrue);
    final canceled = accessRecord(trial(start, renews: false));
    expect(canceled['kind'], 'trial');
    expect(canceled['until'], deadline.millisecondsSinceEpoch);
    final access = Access.fromServer(canceled, start);
    expect(access.renews, isFalse);
    expect(access.canChoosePlan, isTrue);
    expect(accessRecord(trial(deadline, renews: false))['kind'], 'expired');
    final paid = accessRecord(
      response(
        start,
        product: 'nudgr_monthly',
        base: 'monthly',
        until: deadline,
      ),
    );
    expect(paid['kind'], 'monthly');
    expect(paid.containsKey('renews'), isFalse);
  });

  test('a past customer is not offered another trial', () {
    final past = response(start, product: 'nudgr_monthly', base: 'monthly');
    final info = CustomerInfo(
      EntitlementInfos(past.entitlements.all, const {}),
      {},
      [],
      [],
      [],
      past.requestDate,
      'customer',
      {},
      past.requestDate,
    );
    expect(accessRecord(info)['kind'], 'expired');
  });

  test('the trial server is only used over https', () async {
    for (final address in ['', 'http://server.test', 'server.test']) {
      final server = TrialServer(address);
      expect(server.available, isFalse);
      expect(await server.ready('x'), isFalse);
      expect(await server.stopRenewal('x'), isFalse);
    }
    expect(const TrialServer('https://server.test').available, isTrue);
  });

  test('trial expires at 168 hours without creating a subscription', () {
    expect(accessRecord(response(start))['kind'], 'eligible');
    expect(
      accessRecord(
        response(deadline.subtract(const Duration(milliseconds: 1))),
        trialStart: start,
      )['kind'],
      'trial',
    );
    expect(
      accessRecord(response(deadline), trialStart: start)['kind'],
      'expired',
    );
    expect(
      accessRecord(
        response(deadline.add(const Duration(days: 30))),
        trialStart: start,
      )['kind'],
      'expired',
    );
    expect(
      accessRecord(
        response(deadline, product: 'nudgr_lifetime'),
        trialStart: start,
      )['kind'],
      'lifetime',
    );
  });
  test('monthly base and introductory offer are selected independently', () {
    const id = 'nudgr_monthly:monthly';
    const monthly = PricingPhase(
      Period(PeriodUnit.month, 1, 'P1M'),
      RecurrenceMode.infiniteRecurring,
      null,
      Price('₹79', 79000000, 'INR'),
      null,
    );
    const base = SubscriptionOption(
      'monthly',
      id,
      'nudgr_monthly',
      [monthly],
      [],
      true,
      null,
      false,
      monthly,
      null,
      null,
      null,
      null,
    );
    StoreProduct product(String duration) {
      final free = PricingPhase(
        Period(PeriodUnit.day, 7, duration),
        RecurrenceMode.finiteRecurring,
        1,
        const Price('₹0', 0, 'INR'),
        OfferPaymentMode.freeTrial,
      );
      final offer = SubscriptionOption(
        'monthly:trial-7d',
        id,
        'nudgr_monthly',
        [free, monthly],
        [],
        false,
        null,
        false,
        monthly,
        free,
        null,
        null,
        null,
      );
      return StoreProduct(
        id,
        '',
        '',
        79,
        '₹79',
        'INR',
        defaultOption: offer,
        subscriptionOptions: [offer, base],
        subscriptionPeriod: 'P1M',
      );
    }

    for (final duration in ['P7D', 'P1W']) {
      expect(baseOption(product(duration)), base);
      expect(trialOption(product(duration))!.id, 'monthly:trial-7d');
    }
    for (final duration in ['P3D', 'P1M']) {
      expect(trialOption(product(duration)), isNull);
    }
  });
  test(
    'restored lifetime and canceled subscriptions retain their paid period',
    () {
      final end = deadline.add(const Duration(days: 31));
      for (final kind in ['monthly', 'yearly']) {
        final info = response(
          deadline,
          product: 'nudgr_$kind',
          base: kind,
          until: end,
        );
        expect(accessRecord(info)['kind'], kind);
        expect(
          accessRecord(
            response(end, product: 'nudgr_$kind:$kind', until: end),
          )['kind'],
          'expired',
        );
      }
      expect(
        accessRecord(response(end, product: 'nudgr_lifetime'))['kind'],
        'lifetime',
      );
    },
  );

  test(
    'unexpected product, failed verification and missing expiry cannot unlock',
    () {
      for (final info in [
        response(deadline, product: 'other'),
        response(deadline, product: 'nudgr_monthly'),
        response(
          deadline,
          product: 'nudgr_lifetime',
          verification: VerificationResult.failed,
        ),
        response(
          deadline,
          product: 'nudgr_yearly',
          base: 'monthly',
          until: deadline,
        ),
      ]) {
        expect(() => accessRecord(info), throwsStateError);
      }
    },
  );

  test('only configured base plans and exact India prices are offered', () {
    for (final entry in plans.entries) {
      final (name, base, price, _) = entry.value;
      final once = base == 'lifetime';
      final id = once ? entry.key : '${entry.key}:$base';
      StoreProduct product(int amount) => StoreProduct(
        id,
        '',
        name,
        amount.toDouble(),
        '₹$amount',
        'INR',
        productCategory: once
            ? ProductCategory.nonSubscription
            : ProductCategory.subscription,
        defaultOption: once
            ? null
            : SubscriptionOption(
                base,
                id,
                entry.key,
                [],
                [],
                true,
                null,
                false,
                null,
                null,
                null,
                null,
                null,
              ),
        subscriptionPeriod: once ? null : (base == 'monthly' ? 'P1M' : 'P1Y'),
      );
      expect(planFor(product(price)), entry.key);
      expect(planFor(product(price + 1)), isNull);
    }
  });
}
