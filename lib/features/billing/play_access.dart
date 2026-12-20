import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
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

class PlayAccess extends ChangeNotifier with WidgetsBindingObserver {
  PlayAccess(this.uid, this._prefs) {
    WidgetsBinding.instance.addObserver(this);
    _events = _store.purchaseStream.listen(
      _onPurchases,
      onError: (_) => _fail(),
    );
    try {
      final cache = jsonDecode(_prefs.getString(_key) ?? 'null');
      if (cache != null) {
        final saved = Access.fromServer(
          cache,
          DateTime.fromMillisecondsSinceEpoch(cache['checked']),
        );
        if (saved.allows(DateTime.now())) {
          access = saved;
          _schedule();
        }
      }
    } catch (_) {}
    unawaited(refresh(restore: true));
  }

  static final _store = _initializeStore();
  static InAppPurchasePlatform _initializeStore() {
    InAppPurchaseAndroidPlatform.registerPlatform();
    return InAppPurchasePlatform.instance;
  }

  bool get showTrial =>
      access?.kind == 'trial' &&
      allowed &&
      !(_prefs.getBool('${_key}_intro') ?? false);
  Future<void> continueTrial() async {
    await _prefs.setBool('${_key}_intro', true);
    _emit();
  }

  final String uid;
  final SharedPreferences _prefs;
  late final _account = sha256.convert(utf8.encode(uid)).toString();
  String get _key => 'play_access_$_account';
  late final StreamSubscription<List<PurchaseDetails>> _events;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  Timer? _timer;
  Timer? _checkoutTimer;
  bool _closed = false;
  bool busy = false;
  bool checking = true;
  bool pending = false;
  String? message;
  Access? access;
  final products = <String, ProductDetails>{};
  bool get allowed => access?.allows(DateTime.now()) ?? false;
  bool get canBuy =>
      access?.kind == 'expired' && !checking && !pending && !busy && _verified;
  bool _verified = false;
  Future<void> _queue = Future.value();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !checking) {
      unawaited(refresh(restore: !allowed || busy || pending));
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (access == null || access!.kind == 'expired') return;
    _timer = Timer(access!.refreshBy.difference(DateTime.now()), () {
      if (!_closed) unawaited(refresh(restore: true));
    });
  }

  void _emit() {
    if (!_closed) notifyListeners();
  }

  void _fail() {
    busy = false;
    message = 'Could not reach billing. Check your connection and try again.';
    _emit();
  }

  int _request = 0;
  Future<void> _verify([PurchaseDetails? purchase]) async {
    final attempt = ++_request;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != uid || _closed) {
      throw StateError('Account changed');
    }
    final tokens = await Future.wait([
      user.getIdToken(),
      FirebaseAppCheck.instance.getToken(),
    ]);
    final project = Firebase.app().options.projectId;
    final uri = Uri.https(
      'us-central1-$project.cloudfunctions.net',
      '/playAccess',
    );
    final request = await _client.postUrl(uri);
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer ${tokens.first}',
    );
    request.headers.set('X-Firebase-AppCheck', tokens.last ?? '');
    request.write(
      jsonEncode({
        if (purchase != null) ...{
          'product': purchase.productID,
          'token': purchase.verificationData.serverVerificationData,
        },
      }),
    );
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (attempt != _request || response.statusCode != 200 || _closed) {
      throw StateError('Verification failed');
    }
    final json = jsonDecode(body) as Map<String, dynamic>;
    final now = DateTime.now();
    access = Access.fromServer(json, now);
    _verified = true;
    _schedule();
    json['checked'] = now.millisecondsSinceEpoch;
    await _prefs.setString(_key, jsonEncode(json));
    if (purchase != null && !allowed) {
      message = 'Payment not confirmed. Restore purchases before trying again.';
      _verified = false;
    }
    _emit();
  }

  void _onPurchases(List<PurchaseDetails> list) {
    if (_closed) return;
    busy = false;
    _checkoutTimer?.cancel();
    if (list.any(
      (p) =>
          p.status == PurchaseStatus.error ||
          p.status == PurchaseStatus.canceled,
    )) {
      message = 'Checkout did not finish. You can try again.';
      _emit();
    } else {
      unawaited(refresh(receipts: list));
    }
  }

  Future<void> refresh({
    bool restore = false,
    List<PurchaseDetails>? receipts,
  }) {
    return _queue = _queue.then((_) async {
      if (_closed) return;
      checking = true;
      message = null;
      _verified = false;
      _emit();
      try {
        if (receipts == null) {
          await _verify().timeout(const Duration(seconds: 35));
        }
        if (_closed) return;
        if (restore && (access?.kind == 'trial' || !allowed)) {
          final android =
              InAppPurchasePlatformAddition.instance
                  as InAppPurchaseAndroidPlatformAddition;
          final result = await android
              .queryPastPurchases(applicationUserName: _account)
              .timeout(const Duration(seconds: 12));
          if (result.error != null) throw StateError('Store unavailable');
          receipts = result.pastPurchases;
          pending = false;
        }
        for (final item in receipts ?? <PurchaseDetails>[]) {
          if (!plans.containsKey(item.productID) ||
              item is! GooglePlayPurchaseDetails) {
            continue;
          }
          if (item.billingClientPurchase.obfuscatedAccountId != _account) {
            message = 'This purchase belongs to another Nudgr account.';
            _verified = false;
            continue;
          }
          pending = item.status == PurchaseStatus.pending;
          if (pending) {
            message =
                'Payment pending. Access starts after Google Play confirms it.';
          } else if (item.status == PurchaseStatus.purchased ||
              item.status == PurchaseStatus.restored) {
            await _verify(item).timeout(const Duration(seconds: 35));
          }
        }
        if (!allowed && !_closed) {
          final catalog = await _store
              .queryProductDetails(plans.keys.toSet())
              .timeout(const Duration(seconds: 12));
          products.clear();
          for (final p
              in catalog.productDetails.whereType<GooglePlayProductDetails>()) {
            final index = p.subscriptionIndex;
            if (index != null) {
              final offer = p.productDetails.subscriptionOfferDetails![index];
              if (offer.offerId != null ||
                  offer.basePlanId != plans[p.id]?.$2) {
                continue;
              }
            } else if (p.id != 'nudgr_lifetime') {
              continue;
            }
            if (p.currencyCode == 'INR' && p.rawPrice != plans[p.id]?.$3) {
              continue;
            }
            products[p.id] = p;
          }
          if (products.isEmpty) {
            message ??=
                'Plans unavailable. Open the Google Play version and retry.';
          }
        }
      } catch (_) {
        _verified = false;
        _fail();
      } finally {
        _request++;
        checking = false;
        _emit();
      }
    });
  }

  Future<void> buy(String id) async {
    final product = products[id];
    if (!canBuy || product == null || _closed) return;
    busy = true;
    message = null;
    _emit();
    _checkoutTimer = Timer(const Duration(minutes: 2), () {
      busy = false;
      unawaited(refresh(restore: true));
    });
    try {
      final opened = await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          applicationUserName: _account,
        ),
      );
      if (!opened) throw StateError('Checkout unavailable');
    } catch (_) {
      _checkoutTimer?.cancel();
      busy = false;
      message = 'Could not start Google Play checkout. Please retry.';
      _emit();
    }
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    _events.cancel();
    _timer?.cancel();
    _checkoutTimer?.cancel();
    _client.close(force: true);
    super.dispose();
  }
}
