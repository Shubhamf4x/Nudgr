import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'trial_server.dart';

bool get playEdition =>
    const bool.fromEnvironment('NUDGR_PLAY') && Platform.isAndroid;

const plans = {
  'nudgr_monthly': ('Monthly', 'monthly', 79, 'month'),
  'nudgr_yearly': ('Yearly', 'yearly', 499, 'year'),
  'nudgr_lifetime': ('Lifetime', 'lifetime', 999, 'once'),
};

class Access {
  Access(this.kind, this.checked, this.end, {this.renews = false});
  final bool renews;
  final String kind;
  final DateTime checked;
  final DateTime? end;

  factory Access.fromServer(Map<String, dynamic> json, DateTime local) {
    final kind = json['kind'] as String;
    if (!{
      'review',
      'trial',
      'expired',
      'eligible',
      'monthly',
      'yearly',
      'lifetime',
    }.contains(kind)) {
      throw const FormatException();
    }
    final remaining = json['until'] == null
        ? null
        : Duration(milliseconds: (json['until'] as int) - (json['now'] as int));
    if (remaining == null &&
        kind != 'expired' &&
        kind != 'eligible' &&
        kind != 'lifetime') {
      throw const FormatException();
    }
    return Access(
      kind,
      local,
      remaining == null ? null : local.add(remaining),
      renews: json['renews'] == true,
    );
  }

  DateTime get refreshBy {
    final limit = checked.add(const Duration(hours: 24));
    return end != null && end!.isBefore(limit) ? end! : limit;
  }

  bool get canChoosePlan =>
      const {'eligible', 'expired', 'trial'}.contains(kind);

  bool allows(DateTime now) =>
      kind != 'expired' &&
      kind != 'eligible' &&
      !now.isBefore(checked) &&
      now.isBefore(refreshBy);
}

const _apiKey = String.fromEnvironment('REVENUECAT_ANDROID_KEY');
const _entitlement = 'nudgr_pro';

Future<({String customer, DateTime? reviewUntil})> billingAccount(
  FirebaseFirestore db,
  String uid,
) async {
  final ref = db.doc('users/$uid/playTrial/access');
  const server = GetOptions(source: Source.server);
  var snapshot = await ref.get(server);
  if (!snapshot.exists) {
    await db.runTransaction((tx) async {
      if (!(await tx.get(ref)).exists) {
        tx.set(ref, {
          'startedAt': FieldValue.serverTimestamp(),
          'customer': const Uuid().v4(),
        });
      }
    });
    snapshot = await ref.get(server);
  }
  return (
    customer: snapshot.get('customer') as String,
    reviewUntil: (snapshot.data()?['reviewUntil'] as Timestamp?)?.toDate(),
  );
}

Future<DateTime?> confirmedTrial(
  FirebaseFirestore db,
  String uid, {
  bool activate = false,
}) async {
  final ref = db.doc('users/$uid/playTrial/confirmed');
  if (activate) {
    await db.runTransaction((tx) async {
      if (!(await tx.get(ref)).exists) {
        tx.set(ref, {'startedAt': FieldValue.serverTimestamp()});
      }
    });
  }
  final snapshot = await ref.get(const GetOptions(source: Source.server));
  if (!snapshot.exists) return null;
  return (snapshot.get('startedAt') as Timestamp).toDate().toUtc();
}

Map<String, dynamic> accessRecord(
  CustomerInfo info, {
  DateTime? reviewUntil,
  DateTime? trialStart,
}) {
  final now = DateTime.parse(info.requestDate);
  if (info.entitlements.verification == VerificationResult.failed) {
    throw StateError('Unverified customer');
  }
  final pro = info.entitlements.active[_entitlement];
  var kind = trialStart != null
      ? 'trial'
      : info.entitlements.all.containsKey(_entitlement)
      ? 'expired'
      : 'eligible';
  var renews = false;
  DateTime? until = trialStart?.add(const Duration(days: 7));
  if (pro != null) {
    final parts = pro.productIdentifier.split(':');
    final plan = plans[parts.first];
    if (plan == null ||
        pro.store != Store.playStore ||
        !pro.isActive ||
        pro.verification == VerificationResult.failed ||
        (pro.productPlanIdentifier != null &&
            pro.productPlanIdentifier != plan.$2) ||
        (parts.length > 1 && parts.last != plan.$2)) {
      throw StateError('Unexpected purchase');
    }
    kind = plan.$2;
    until = pro.expirationDate == null
        ? null
        : DateTime.parse(pro.expirationDate!);
    if ((kind == 'lifetime') != (until == null)) {
      throw StateError('Unexpected expiry');
    }
    if (pro.periodType == PeriodType.trial) {
      kind = 'trial';
      renews = pro.willRenew;
    }
  }
  if (pro == null && reviewUntil != null && reviewUntil.isAfter(now)) {
    kind = 'review';
    until = reviewUntil;
  }
  if (until != null && !until.isAfter(now)) {
    kind = 'expired';
    until = null;
  }
  return {
    'kind': kind,
    if (renews && kind == 'trial') 'renews': true,
    'now': now.millisecondsSinceEpoch,
    'until': until?.millisecondsSinceEpoch,
  };
}

String? planFor(StoreProduct product) {
  final id = product.identifier.split(':').first;
  final plan = plans[id];
  if (plan == null ||
      (product.currencyCode == 'INR' && product.price != plan.$3)) {
    return null;
  }
  if (id == 'nudgr_lifetime') {
    return product.identifier == id &&
            product.productCategory == ProductCategory.nonSubscription
        ? id
        : null;
  }
  final option = baseOption(product);
  if (option == null ||
      !option.isBasePlan ||
      option.isPrepaid ||
      option.id != plan.$2 ||
      product.subscriptionPeriod != (plan.$2 == 'monthly' ? 'P1M' : 'P1Y')) {
    return null;
  }
  return id;
}

SubscriptionOption? trialOption(StoreProduct product) {
  if (planFor(product) != 'nudgr_monthly') return null;
  return (product.subscriptionOptions ?? const <SubscriptionOption>[])
      .where(
        (o) =>
            !o.isBasePlan &&
            !o.isPrepaid &&
            o.id.startsWith('monthly:') &&
            o.pricingPhases.length == 2 &&
            o.freePhase?.price.amountMicros == 0 &&
            const {'P7D', 'P1W'}.contains(o.freePhase?.billingPeriod?.iso8601),
      )
      .firstOrNull;
}

SubscriptionOption? baseOption(StoreProduct product) {
  final base = plans[product.identifier.split(':').first]?.$2;
  return (product.subscriptionOptions ??
          [if (product.defaultOption != null) product.defaultOption!])
      .where((o) => o.isBasePlan && o.id == base && !o.isPrepaid)
      .firstOrNull;
}

class PlayAccess extends ChangeNotifier with WidgetsBindingObserver {
  PlayAccess(
    this.uid,
    this._prefs, {
    this.trialServer = TrialServer.configured,
  }) {
    WidgetsBinding.instance.addObserver(this);
    if (!_apiKey.startsWith('goog_')) {
      checking = false;
      message = 'Google Play billing has not been configured for this build.';
      return;
    }
    try {
      final cache = jsonDecode(_prefs.getString(_key) ?? 'null');
      if (cache != null) {
        final saved = Access.fromServer(
          cache,
          DateTime.fromMillisecondsSinceEpoch(cache['checked']),
        );
        _prior = cache;
        if (saved.allows(DateTime.now())) {
          access = saved;
          _schedule();
        }
      }
    } catch (_) {}
    unawaited(refresh());
  }

  Map<String, dynamic>? _prior;

  final String uid;
  final TrialServer trialServer;
  final SharedPreferences _prefs;
  late final _key = 'play_store_v3_${sha256.convert(utf8.encode(uid))}';
  static Future<void> _queue = Future.value();
  Timer? _timer;
  bool _closed = false;
  bool _verified = false;
  bool busy = false;
  bool checking = true;
  String? message;
  Access? access;
  final products = <String, Package>{};
  bool get allowed => access?.allows(DateTime.now()) ?? false;
  bool get canBuy =>
      access?.canChoosePlan == true && !checking && !busy && _verified;

  bool get renewalPending => allowed && access!.renews;

  bool _googleTrialFailed = false;

  bool get canStartTrial => access?.kind == 'eligible';

  bool get trialInGooglePlay {
    final monthly = products['nudgr_monthly']?.storeProduct;
    return canStartTrial &&
        !_googleTrialFailed &&
        trialServer.available &&
        monthly != null &&
        trialOption(monthly) != null;
  }

  Future<void> startTrial() async {
    final package = products['nudgr_monthly'];
    if (!canBuy || !trialInGooglePlay || package == null) return;
    await _run(package: package, trial: true);
  }

  Future<void> confirmTrial() async {
    if (!canStartTrial || trialInGooglePlay || checking || busy) return;
    await _run(activate: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !checking && !busy) {
      unawaited(refresh());
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!allowed) return;
    final left = access!.refreshBy.difference(DateTime.now());
    const retry = Duration(minutes: 1);
    _timer = Timer(renewalPending && left > retry ? retry : left, () {
      _emit();
      if (!_closed) unawaited(refresh());
    });
  }

  void _emit() {
    if (!_closed) notifyListeners();
  }

  void _checkUser() {
    if (_closed || FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Account changed');
    }
  }

  Future<void> _identify(String customer) async {
    if (!await Purchases.isConfigured) {
      await Purchases.configure(
        PurchasesConfiguration(_apiKey)
          ..appUserID = customer
          ..deviceIdentifierCollectionMode =
              DeviceIdentifierCollectionMode.manualOnly
          ..entitlementVerificationMode =
              EntitlementVerificationMode.informational,
      );
    } else if (await Purchases.appUserID != customer) {
      await Purchases.logIn(customer);
    }
    if (await Purchases.appUserID != customer) {
      throw StateError('Wrong account');
    }
    _checkUser();
  }

  Future<void> _apply(
    CustomerInfo info,
    DateTime? reviewUntil,
    DateTime? trialStart,
  ) async {
    _checkUser();
    final record = accessRecord(
      info,
      reviewUntil: reviewUntil,
      trialStart: trialStart,
    );
    final local = DateTime.now();
    final prior = _prior;
    if (prior != null) {
      if (prior['now'] > record['now']) throw StateError('Stale response');
      if (prior['now'] == record['now'] && prior['kind'] == record['kind']) {
        record['checked'] = prior['checked'];
      }
    }
    record['checked'] ??= local.millisecondsSinceEpoch;
    access = Access.fromServer(
      record,
      DateTime.fromMillisecondsSinceEpoch(record['checked']),
    );
    if (access!.end != null && !allowed) {
      throw StateError('Refresh required');
    }
    _schedule();
    _prior = record;
    await _prefs.setString(_key, jsonEncode(record));
    _emit();
  }

  Future<void> refresh() => _run();

  Future<void> buy(String id) async {
    final package = products[id];
    if (!canBuy || package == null) return;
    await _run(package: package);
  }

  Future<void> _stopRenewal(
    String customer,
    DateTime? reviewUntil,
    DateTime? trialStart,
  ) async {
    if (!renewalPending) return;
    if (!await trialServer.stopRenewal(customer)) return;
    _checkUser();
    await Purchases.invalidateCustomerInfoCache();
    await _apply(await Purchases.getCustomerInfo(), reviewUntil, trialStart);
  }

  Future<void> _run({
    Package? package,
    bool trial = false,
    bool activate = false,
  }) {
    if (_closed || busy || !_apiKey.startsWith('goog_')) return Future.value();
    busy = package != null || activate;
    checking = !busy;
    _verified = false;
    message = null;
    _emit();
    return _queue = _queue.then((_) async {
      try {
        _checkUser();
        final account = await billingAccount(
          FirebaseFirestore.instance,
          uid,
        ).timeout(const Duration(seconds: 15));
        _checkUser();
        await _identify(account.customer);
        await Purchases.invalidateCustomerInfoCache();
        final info = await Purchases.getCustomerInfo();
        _checkUser();
        final db = FirebaseFirestore.instance;
        final subscribed = info.entitlements.active.containsKey(_entitlement);
        final start = subscribed
            ? null
            : await confirmedTrial(
                db,
                uid,
              ).timeout(const Duration(seconds: 15));
        await _apply(info, account.reviewUntil, start);
        if (!access!.canChoosePlan) return;
        if (activate && access!.kind == 'eligible') {
          final started = await confirmedTrial(
            db,
            uid,
            activate: true,
          ).timeout(const Duration(seconds: 20));
          _checkUser();
          await Purchases.invalidateCustomerInfoCache();
          await _apply(
            await Purchases.getCustomerInfo(),
            account.reviewUntil,
            started,
          );
        }
        if (package == null) {
          await _stopRenewal(account.customer, account.reviewUntil, start);
        }
        if (package != null) {
          _checkUser();
          final product = package.storeProduct;
          final option = trial ? trialOption(product) : baseOption(product);
          if (trial) {
            if (access!.kind != 'eligible') {
              message = 'The free trial is no longer available. Choose a plan.';
              return;
            }
            if (option == null || !await trialServer.ready(account.customer)) {
              _googleTrialFailed = true;
              message = 'Google Play can’t start your trial right now. Tap 7 days trial again to start it in Nudgr.';
              return;
            }
            _checkUser();
          }
          if (option == null && product.identifier != 'nudgr_lifetime') {
            message = 'This offer is no longer available. Refresh to see current plans.';
            return;
          }
          final result = await Purchases.purchase(
            option != null
                ? PurchaseParams.subscriptionOption(option)
                : PurchaseParams.package(package),
          );
          await _apply(result.customerInfo, account.reviewUntil, start);
          if (trial && renewalPending) {
            await _stopRenewal(account.customer, account.reviewUntil, start);
            return;
          }
          if (!allowed || (!trial && access!.canChoosePlan)) {
            message =
                'Purchase not confirmed. Tap Retry to check your account.';
          }
          return;
        }
        products.clear();
        final offering = (await Purchases.getOfferings()).current;
        for (final item in offering?.availablePackages ?? <Package>[]) {
          final id = planFor(item.storeProduct);
          if (id != null) products[id] = item;
        }
        _verified = products.isNotEmpty;
        if (!_verified) {
          message = 'No plans available. Please retry in Google Play.';
        }
      } on PlatformException catch (error) {
        final code = PurchasesErrorHelper.getErrorCode(error);
        message = switch (code) {
          PurchasesErrorCode.purchaseCancelledError => 'Checkout canceled.',
          PurchasesErrorCode.paymentPendingError =>
            'Payment pending. Reopen Nudgr once Google Play confirms it.',
          PurchasesErrorCode.receiptAlreadyInUseError =>
            'Sign in with the original Nudgr account.',
          PurchasesErrorCode.productAlreadyPurchasedError
              when access?.kind == 'trial' =>
            'Monthly is available when your trial ends. Yearly and Lifetime are available now.',
          PurchasesErrorCode.productAlreadyPurchasedError =>
            'Already purchased. Check your original Nudgr account.',
          _ => 'Unable to verify access. Reconnect and retry.',
        };
        _verified =
            package != null &&
            code == PurchasesErrorCode.purchaseCancelledError;
      } catch (_) {
        message = 'Unable to verify access. Reconnect and retry.';
      } finally {
        checking = false;
        busy = false;
        _emit();
      }
    });
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }
}
