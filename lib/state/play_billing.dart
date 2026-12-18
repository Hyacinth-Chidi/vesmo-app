import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// Where a Google Play purchase stands, as Google reports it.
enum PlayStatus { pending, purchased, restored, error, canceled }

/// One purchase update from Google Play.
class PlayUpdate {
  PlayUpdate({required this.productId, required this.token, required this.status, this.error, this.raw});
  final String productId;

  /// Google's purchase token: what the server checks with Google.
  final String token;
  final PlayStatus status;
  final String? error;

  /// The plugin's own record of the purchase, needed to finish it.
  final Object? raw;
}

/// A Google Play product. [price] is Google's, formatted in the buyer's currency.
class PlayProduct {
  PlayProduct({required this.id, required this.price, this.raw});
  final String id;
  final String price;
  final Object? raw;
}

/// Google Play billing, behind an interface so tests can replace it.
abstract class PlayBilling {
  /// Purchase updates, for as long as the app runs.
  Stream<List<PlayUpdate>> get updates;

  /// Whether Google Play billing works on this phone.
  Future<bool> available();

  /// Google's details for [ids]. IDs Google doesn't know are left out.
  Future<Map<String, PlayProduct>> products(Set<String> ids);

  /// Opens Google's checkout for [product]. [accountId] is the customer's
  /// public ID; Google keeps it on the purchase as its obfuscatedAccountId.
  Future<void> buy(PlayProduct product, {required String accountId});

  /// Asks Google for purchases nobody finished. They arrive on [updates] as restored.
  Future<void> restore();

  /// Finishes a purchase with Google. Never throws.
  Future<void> complete(PlayUpdate update);
}

final playBillingProvider = Provider<PlayBilling>((ref) => PluginPlayBilling());

/// [PlayBilling] on the in_app_purchase plugin.
class PluginPlayBilling implements PlayBilling {
  InAppPurchase get _iap => InAppPurchase.instance;

  @override
  Stream<List<PlayUpdate>> get updates => _iap.purchaseStream.map((list) => [for (final p in list) _update(p)]);

  static PlayUpdate _update(PurchaseDetails p) => PlayUpdate(
        productId: p.productID,
        token: p.verificationData.serverVerificationData,
        status: switch (p.status) {
          PurchaseStatus.pending => PlayStatus.pending,
          PurchaseStatus.purchased => PlayStatus.purchased,
          PurchaseStatus.restored => PlayStatus.restored,
          PurchaseStatus.error => PlayStatus.error,
          PurchaseStatus.canceled => PlayStatus.canceled,
        },
        error: p.error?.message,
        raw: p,
      );

  @override
  Future<bool> available() async {
    try {
      return await _iap.isAvailable();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Map<String, PlayProduct>> products(Set<String> ids) async {
    if (ids.isEmpty) return const {};
    final r = await _iap.queryProductDetails(ids);
    return {for (final d in r.productDetails) d.id: PlayProduct(id: d.id, price: d.price, raw: d)};
  }

  @override
  Future<void> buy(PlayProduct product, {required String accountId}) async {
    // A consumable that the server consumes once it has credited the pack,
    // so the app never consumes it. applicationUserName becomes Google's
    // obfuscatedAccountId on Android.
    await _iap.buyConsumable(
      purchaseParam: PurchaseParam(productDetails: product.raw! as ProductDetails, applicationUserName: accountId),
      autoConsume: false,
    );
  }

  @override
  Future<void> restore() => _iap.restorePurchases();

  @override
  Future<void> complete(PlayUpdate update) async {
    final raw = update.raw;
    if (raw is! PurchaseDetails || !raw.pendingCompletePurchase) return;
    try {
      await _iap.completePurchase(raw);
    } catch (_) {
      // The server has usually consumed the purchase already, which Google
      // counts as finished, so finishing it again is refused. Nothing to do.
    }
  }
}
