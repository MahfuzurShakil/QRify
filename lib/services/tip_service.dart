import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart'
    show InAppPurchasePlatform;

// ─── Tip (Buy Me a Coffee) via Google Play Billing ───────────────────────────
// Play Console এ এই ৩টা product ID দিয়ে "One-time products" (consumable) বানাতে হবে।
class TipService extends ChangeNotifier {
  TipService._();
  static final instance = TipService._();

  static const productIds = <String>[
    'coffee_small',
    'coffee_big',
    'coffee_cake'
  ];

  final _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  bool available = false;
  bool loading = true;
  bool purchasing = false;
  List<ProductDetails> products = [];

  /// Fires once per completed tip, so the UI can show a thank-you.
  final _thanks = StreamController<void>.broadcast();
  Stream<void> get onThanks => _thanks.stream;
  String? error;

  /// Play Billing এর আসল response (code + message) — screen এ ছোট করে দেখাই,
  /// যাতে live device এ কেন দাম আসছে না সেটা সরাসরি বোঝা যায়।
  String? details;
  bool _needsReconnect = false;

  Future<void>? _initFuture;

  /// Concurrent call হলে একটাই request চলবে।
  Future<void> init() =>
      _initFuture ??= _load().whenComplete(() => _initFuture = null);

  Future<void> _load() async {
    _sub ??= _iap.purchaseStream.listen(_onPurchases, onError: (_) {
      purchasing = false;
      notifyListeners();
    });
    // আগে load হয়ে থাকলে skeleton না দেখিয়ে আগের দামগুলোই দেখাও
    loading = products.isEmpty;
    error = null;
    details = null;
    notifyListeners();
    try {
      final platform = InAppPurchasePlatform.instance;
      if (platform is InAppPurchaseAndroidPlatform) {
        // Plugin এর নিজের shared manager (নতুন বানালে Java side এর একই
        // BillingClient এ দুইটা connection লেগে যায়)।
        // ignore: invalid_use_of_visible_for_testing_member
        await _loadAndroid(platform.billingClientManager);
      } else {
        await _loadGeneric();
      }
    } on TimeoutException {
      _needsReconnect = true;
      error = 'Google Play is taking too long to respond. Please try again.';
      details ??= 'Timeout while talking to Play Billing';
    } catch (e) {
      _needsReconnect = true;
      error = 'Could not load tips. Please try again.';
      details = '$e';
    }
    if (error != null) debugPrint('TipService: $error | $details');
    // Debug build এ Play product থাকে না — UI দেখার জন্য dummy দাম
    if (kDebugMode && products.isEmpty) {
      products = [
        ProductDetails(
            id: 'coffee_small',
            title: 'Coffee',
            description: '',
            price: '৳120',
            rawPrice: 120,
            currencyCode: 'BDT'),
        ProductDetails(
            id: 'coffee_big',
            title: 'Big coffee',
            description: '',
            price: '৳350',
            rawPrice: 350,
            currencyCode: 'BDT'),
        ProductDetails(
            id: 'coffee_cake',
            title: 'Coffee & cake',
            description: '',
            price: '৳600',
            rawPrice: 600,
            currencyCode: 'BDT'),
      ];
      error = null;
      details = null;
    }
    loading = false;
    notifyListeners();
  }

  // ── Android: plugin এর wrapper বাদ দিয়ে সরাসরি BillingClient ──────────────
  // InAppPurchase.queryProductDetails() inapp + subs দুইবার query করে, আর
  // SERVICE_DISCONNECTED পেলে চুপচাপ নিজে নিজে আবার চেষ্টা করতে থাকে (কোনো
  // সীমা নেই) — ফলে loading শেষ হয় না, আর আসল error টাও কখনো জানা যায় না।
  // এখানে একবারই query করি, আর Play যা বলে সেটাই দেখাই।
  Future<void> _loadAndroid(BillingClientManager mgr) async {
    if (_needsReconnect) {
      _needsReconnect = false;
      await mgr
          .reconnectWithBillingChoiceMode(BillingChoiceMode.playBillingOnly)
          .timeout(const Duration(seconds: 10));
    }

    available = await mgr
        .runWithClientNonRetryable((c) => c.isReady())
        .timeout(const Duration(seconds: 10));
    if (!available) {
      _needsReconnect = true;
      error = 'Could not connect to Google Play. Make sure you are signed in '
          'to the Play Store, then try again.';
      details = 'BillingClient not ready';
      return;
    }

    // NonRetryable: SERVICE_DISCONNECTED এ অসীম retry না করে সরাসরি ফল দেয়
    final res = await mgr
        .runWithClientNonRetryable((c) => c.queryProductDetails(
              productList: [
                for (final id in productIds)
                  ProductWrapper(productId: id, productType: ProductType.inapp),
              ],
            ))
        .timeout(const Duration(seconds: 15));

    final r = res.billingResult;
    if (r.responseCode != BillingResponse.ok) {
      if (r.responseCode == BillingResponse.serviceDisconnected ||
          r.responseCode == BillingResponse.serviceUnavailable ||
          r.responseCode == BillingResponse.serviceTimeout) {
        _needsReconnect = true;
      }
      error = _messageFor(r.responseCode);
      details = '${r.responseCode.name}'
          '${(r.debugMessage ?? '').isEmpty ? '' : ' · ${r.debugMessage}'}';
      return;
    }

    final list = <ProductDetails>[
      for (final w in res.productDetailsList)
        ...GooglePlayProductDetails.fromProductDetails(w),
    ]..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
    if (list.isNotEmpty) products = list;

    final found = list.map((p) => p.id).toSet();
    final missing = productIds.where((id) => !found.contains(id)).toList();
    if (products.isEmpty) {
      error = 'Tips are not set up yet. Please check back later.';
    }
    if (missing.isNotEmpty) {
      details = 'Not found in Play: ${missing.join(', ')}';
    }
  }

  Future<void> _loadGeneric() async {
    available = await _iap.isAvailable().timeout(const Duration(seconds: 10));
    if (!available) {
      error = 'The store is not available on this device.';
      return;
    }
    final res = await _iap
        .queryProductDetails(productIds.toSet())
        .timeout(const Duration(seconds: 15));
    if (res.productDetails.isNotEmpty) {
      products = [...res.productDetails]
        ..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
    }
    if (products.isEmpty) {
      error = 'Tips are not available right now.';
      details = res.error?.message ??
          (res.notFoundIDs.isEmpty ? null : 'Not found: ${res.notFoundIDs}');
    }
  }

  static String _messageFor(BillingResponse code) {
    switch (code) {
      case BillingResponse.billingUnavailable:
        return 'Google Play Billing is not available. Install QRify from the '
            'Play Store and sign in to your Google account.';
      case BillingResponse.developerError:
      case BillingResponse.itemUnavailable:
        return 'Tips are not set up yet. Please check back later.';
      case BillingResponse.featureNotSupported:
        return 'Please update the Google Play Store app and try again.';
      case BillingResponse.networkError:
      case BillingResponse.serviceUnavailable:
      case BillingResponse.serviceTimeout:
        return 'Network problem. Check your connection and try again.';
      default:
        return 'Could not load tips. Please try again.';
    }
  }

  Future<void> buy(ProductDetails p) async {
    if (purchasing) return;
    if (kDebugMode && !available) {
      _thanks.add(null); // debug: thank-you flow দেখাও
      return;
    }
    purchasing = true;
    notifyListeners();
    try {
      // Consumable: একই tip বারবার দেওয়া যাবে
      await _iap.buyConsumable(
          purchaseParam: PurchaseParam(productDetails: p), autoConsume: true);
    } catch (_) {
      purchasing = false;
      notifyListeners();
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.status == PurchaseStatus.purchased ||
          p.status == PurchaseStatus.restored) {
        _thanks.add(null);
      }
      if (p.status != PurchaseStatus.pending) purchasing = false;
      if (p.pendingCompletePurchase) await _iap.completePurchase(p);
    }
    notifyListeners();
  }
}
