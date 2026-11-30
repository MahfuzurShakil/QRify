import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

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
    notifyListeners();
    try {
      // কিছু device এ Play Billing connect না হলে future কখনো শেষ হয় না —
      // তাই timeout না দিলে skeleton সারাজীবন ঘুরতে থাকে।
      available = await _iap
          .isAvailable()
          .timeout(const Duration(seconds: 10), onTimeout: () => false);
      if (available) {
        final res = await _iap
            .queryProductDetails(productIds.toSet())
            .timeout(const Duration(seconds: 15));
        if (res.error != null) {
          debugPrint('TipService query error: ${res.error}');
        }
        if (res.notFoundIDs.isNotEmpty) {
          debugPrint('TipService notFound: ${res.notFoundIDs}');
        }
        if (res.productDetails.isNotEmpty) {
          products = res.productDetails
            ..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
        }
        if (products.isEmpty) error = 'Tips are not available right now.';
      } else {
        error = 'Could not connect to Google Play. Please try again.';
      }
    } on TimeoutException {
      error = 'Google Play is taking too long. Please try again.';
    } catch (e) {
      debugPrint('TipService init failed: $e');
      error = 'Could not load tips. Please try again.';
    }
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
    }
    loading = false;
    notifyListeners();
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
