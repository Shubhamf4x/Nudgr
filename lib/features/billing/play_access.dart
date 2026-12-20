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

bool get playEdition =>
    const bool.fromEnvironment('NUDGR_PLAY') && Platform.isAndroid;

const plans = {
  'nudgr_monthly': ('Monthly', 'monthly', 79, 'month'),
  'nudgr_yearly': ('Yearly', 'yearly', 499, 'year'),
  'nudgr_lifetime': ('Lifetime', 'lifetime', 999, 'once'),
};

class Access {
  Access(this.kind, this.checked, this.end);
  final String kind;
  final DateTime checked;
  final DateTime? end;

  factory Access.fromServer(Map<String, dynamic> json, DateTime local) {
    final kind = json['kind'] as String;
    if (!{'trial', 'expired', 'monthly', 'yearly', 'lifetime'}.contains(kind)) {
      throw const FormatException();
    }
    final remaining = json['until'] == null
        ? null
        : Duration(milliseconds: (json['until'] as int) - (json['now'] as int));
    if (remaining == null && kind != 'expired' && kind != 'lifetime') {
      throw const FormatException();
    }
    return Access(kind, local, remaining == null ? null : local.add(remaining));
  }

  DateTime get refreshBy {
    final limit = checked.add(const Duration(hours: 24));
    return end != null && end!.isBefore(limit) ? end! : limit;
  }

  bool allows(DateTime now) =>
      kind != 'expired' && !now.isBefore(checked) && now.isBefore(refreshBy);
}

const _apiKey = String.fromEnvironment('REVENUECAT_ANDROID_KEY');
const _entitlement = 'nudgr_pro';

Future<({DateTime started, String customer})> trialFor(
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
    started: (snapshot.get('startedAt') as Timestamp).toDate(),
    customer: snapshot.get('customer') as String,
  );
}

Map<String, dynamic> accessRecord(DateTime started, CustomerInfo info) {
  final now = DateTime.parse(info.requestDate);
  if (info.entitlements.verification == VerificationResult.failed) {
    throw StateError('Unverified customer');
  }
  final pro = info.entitlements.active[_entitlement];
  var kind = 'trial';
  DateTime? until = started.add(const Duration(days: 7));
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
  }
  if (until != null && !until.isAfter(now)) {
    kind = 'expired';
    until = null;
  }
  return {
    'kind': kind,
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
  final option = product.defaultOption;
  if (option == null ||
      !option.isBasePlan ||
      option.isPrepaid ||
      option.id != plan.$2 ||
      product.subscriptionPeriod != (plan.$2 == 'monthly' ? 'P1M' : 'P1Y')) {
    return null;
  }
  return id;
}

class PlayAccess extends ChangeNotifier with WidgetsBindingObserver {
  PlayAccess(this.uid, this._prefs) {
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
  ({DateTime started, String customer})? _trial;
  final String uid;
  final SharedPreferences _prefs;
  late final _key = 'rc_access_${sha256.convert(utf8.encode(uid))}';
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
      access?.kind == 'expired' && !checking && !busy && _verified;
  bool get showTrial =>
      access?.kind == 'trial' &&
      allowed &&
      !(_prefs.getBool('${_key}_intro') ?? false);

  Future<void> continueTrial() async {
    await _prefs.setBool('${_key}_intro', true);
    _emit();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !checking && !busy) {
      unawaited(refresh());
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (access == null || access!.kind == 'expired') return;
    _timer = Timer(access!.refreshBy.difference(DateTime.now()), () {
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

  Future<void> _apply(CustomerInfo info, DateTime started) async {
    _checkUser();
    final record = accessRecord(started, info);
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
    if (access!.kind != 'expired' && !allowed) {
      throw StateError('Refresh required');
    }
    _schedule();
    _prior = record;
    await _prefs.setString(_key, jsonEncode(record));
    _emit();
  }

  Future<void> refresh({bool restore = false}) => _run(restore: restore);

  Future<void> buy(String id) async {
    final package = products[id];
    if (!canBuy || package == null) return;
    await _run(package: package);
  }

  Future<void> _run({bool restore = false, Package? package}) {
    if (_closed || busy || !_apiKey.startsWith('goog_')) return Future.value();
    busy = package != null;
    checking = !busy;
    _verified = false;
    message = null;
    _emit();
    return _queue = _queue.then((_) async {
      try {
        _checkUser();
        final trial = _trial ??= await trialFor(
          FirebaseFirestore.instance,
          uid,
        ).timeout(const Duration(seconds: 15));
        _checkUser();
        await _identify(trial.customer);
        await Purchases.invalidateCustomerInfoCache();
        final info = restore
            ? await Purchases.restorePurchases()
            : await Purchases.getCustomerInfo();
        await _apply(info, trial.started);
        if (allowed) return;
        if (package != null) {
          _checkUser();
          final result = await Purchases.purchase(
            PurchaseParams.package(package),
          );
          await _apply(result.customerInfo, trial.started);
          if (!allowed) message = 'Purchase not confirmed. Restore purchases before trying again.';
          return;
        }
        if (restore) message = 'No current purchase found for this account.';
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
          PurchasesErrorCode.productAlreadyPurchasedError =>
            'Already purchased. Restore your purchases.',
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
