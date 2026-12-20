import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/features/billing/play_access.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

final start = DateTime.utc(2027, 1, 1);
final deadline = start.add(const Duration(days: 7));

CustomerInfo response(
  DateTime now, {
  String? product,
  String? base,
  DateTime? until,
  VerificationResult verification = VerificationResult.verified,
}) {
  final date = now.toIso8601String();
  final active = <String, EntitlementInfo>{
    if (product != null)
      'nudgr_pro': EntitlementInfo(
        'nudgr_pro',
        true,
        false,
        date,
        date,
        product,
        true,
        expirationDate: until?.toIso8601String(),
        productPlanIdentifier: base,
        store: Store.playStore,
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
  test('reinstall reuses the customer and first timestamp, other accounts are separate', () async {
    final db = FakeFirebaseFirestore();
    final trial = await trialFor(db, 'first');
    expect(await trialFor(db, 'first'), trial);
    expect((await trialFor(db, 'other')).customer, isNot(trial.customer));
  });

  test('server dates end the trial at 168 hours and revoked access returns to expired', () {
    expect(
      accessRecord(
        start,
        response(deadline.subtract(const Duration(milliseconds: 1))),
      )['kind'],
      'trial',
    );
    expect(accessRecord(start, response(deadline))['kind'], 'expired');
    expect(
      accessRecord(
        start,
        response(deadline.add(const Duration(days: 1))),
      )['kind'],
      'expired',
    );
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
        expect(accessRecord(start, info)['kind'], kind);
        expect(
          accessRecord(
            start,
            response(end, product: 'nudgr_$kind:$kind', until: end),
          )['kind'],
          'expired',
        );
      }
      expect(
        accessRecord(start, response(end, product: 'nudgr_lifetime'))['kind'],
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
        expect(() => accessRecord(start, info), throwsStateError);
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
