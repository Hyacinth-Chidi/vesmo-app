import 'dart:typed_data';

// Data shapes of the Vesmo customer API (backend/internal/httpapi).
// The toJson of a saved shape writes exactly what its fromJson reads: the app
// keeps a copy of its screens on the phone (state/snapshots.dart).

DateTime _t(Object? v) => DateTime.parse(v as String);
DateTime? _tn(Object? v) => v == null ? null : DateTime.parse(v as String);
int? _in(Object? v) => v == null ? null : (v as num).toInt();

class Tokens {
  Tokens({required this.access, required this.accessExpiresAt, required this.refresh, this.me});
  factory Tokens.fromJson(Map<String, dynamic> j) => Tokens(
        access: j['access_token'] as String,
        accessExpiresAt: _t(j['access_expires_at']),
        refresh: j['refresh_token'] as String,
        me: j['me'] is Map<String, dynamic> ? Me.fromJson(j['me'] as Map<String, dynamic>) : null,
      );
  final String access;
  final DateTime accessExpiresAt;
  final String refresh;

  /// The profile, when the server sends it with a sign-in or sign-up (it
  /// saves a trip); null from older servers and token refreshes.
  final Me? me;
}

class Service {
  Service({required this.slug, required this.name, this.fromCredits, required this.inStock, required this.countryCount, required this.popular});
  factory Service.fromJson(Map<String, dynamic> j) => Service(
        slug: j['slug'] as String,
        name: j['name'] as String,
        fromCredits: _in(j['from_credits']),
        inStock: j['in_stock'] as bool? ?? false,
        countryCount: _in(j['country_count']) ?? 0,
        popular: j['popular'] as bool? ?? false,
      );
  Map<String, dynamic> toJson() => {
        'slug': slug,
        'name': name,
        'from_credits': fromCredits,
        'in_stock': inStock,
        'country_count': countryCount,
        'popular': popular,
      };
  final String slug, name;
  final int? fromCredits;
  final bool inStock;
  final int countryCount;
  final bool popular;
}

class Country {
  Country({required this.slug, required this.name, required this.iso, required this.prefix, required this.credits, this.successRate, required this.inStock});
  factory Country.fromJson(Map<String, dynamic> j) => Country(
        slug: j['slug'] as String,
        name: j['name'] as String,
        iso: j['iso'] as String? ?? '',
        prefix: j['prefix'] as String? ?? '',
        credits: (j['credits'] as num).toInt(),
        successRate: (j['success_rate'] as num?)?.toDouble(),
        inStock: j['in_stock'] as bool? ?? false,
      );
  final String slug, name, iso, prefix;
  final int credits;
  final double? successRate;
  final bool inStock;
}

class Sms {
  Sms({required this.sender, required this.text, required this.code, required this.receivedAt});
  factory Sms.fromJson(Map<String, dynamic> j) => Sms(
        sender: j['sender'] as String? ?? '',
        text: j['text'] as String? ?? '',
        code: j['code'] as String? ?? '',
        receivedAt: _t(j['received_at']),
      );
  Map<String, dynamic> toJson() => {'sender': sender, 'text': text, 'code': code, 'received_at': receivedAt.toIso8601String()};
  final String sender, text, code;
  final DateTime receivedAt;
}

class Order {
  Order({
    required this.id, required this.service, required this.country, this.countryIso = '', required this.credits,
    required this.status, required this.phone, this.expiresAt, required this.createdAt, required this.needsReview,
    required this.canCancel, required this.sms,
  });
  factory Order.fromJson(Map<String, dynamic> j) => Order(
        id: j['id'] as String,
        service: j['service'] as String,
        country: j['country'] as String,
        countryIso: j['country_iso'] as String? ?? '',
        credits: (j['credits'] as num).toInt(),
        status: j['status'] as String,
        phone: j['phone'] as String? ?? '',
        expiresAt: _tn(j['expires_at']),
        createdAt: _t(j['created_at']),
        needsReview: j['needs_review'] as bool? ?? false,
        canCancel: j['can_cancel'] as bool? ?? false,
        sms: [for (final s in (j['sms'] as List? ?? const [])) Sms.fromJson(s as Map<String, dynamic>)],
      );
  Map<String, dynamic> toJson() => {
        'id': id,
        'service': service,
        'country': country,
        'country_iso': countryIso,
        'credits': credits,
        'status': status,
        'phone': phone,
        'expires_at': expiresAt?.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
        'needs_review': needsReview,
        'can_cancel': canCancel,
        'sms': [for (final s in sms) s.toJson()],
      };
  final String id, service, country, status, phone;

  /// The country's two-letter code from the catalogue (any case), or '' when
  /// the server didn't send one. Used for the flag on the number's SIM card.
  final String countryIso;
  final int credits;
  final DateTime? expiresAt;
  final DateTime createdAt;
  final bool needsReview, canCancel;
  final List<Sms> sms;

  bool get isActive => status == 'ACTIVE';
  String? get firstCode => sms.map((s) => s.code).where((c) => c.isNotEmpty).firstOrNull;
}

class Me {
  Me({required this.id, required this.email, required this.name, required this.emailVerified, required this.balance, this.supportUnread = 0});
  factory Me.fromJson(Map<String, dynamic> j) => Me(
        id: j['id'] as String,
        email: j['email'] as String,
        name: j['name'] as String? ?? '',
        emailVerified: j['email_verified'] as bool? ?? false,
        balance: (j['balance'] as num).toInt(),
        supportUnread: (j['support_unread'] as num?)?.toInt() ?? 0,
      );
  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'name': name,
        'email_verified': emailVerified,
        'balance': balance,
        'support_unread': supportUnread,
      };
  final String id, email, name;
  final bool emailVerified;
  final int balance;
  /// Support conversations with a reply the customer hasn't seen.
  final int supportUnread;
}

class LedgerEntry {
  LedgerEntry({required this.id, required this.kind, required this.amount, required this.createdAt, this.orderId,
      this.paidMinor, this.paidCurrency});
  factory LedgerEntry.fromJson(Map<String, dynamic> j) {
    final paid = j['paid'] as Map<String, dynamic>?;
    return LedgerEntry(
      id: (j['id'] as num).toInt(),
      kind: j['kind'] as String,
      amount: (j['amount'] as num).toInt(),
      createdAt: _t(j['created_at']),
      orderId: j['order_id'] as String?,
      paidMinor: _in(paid?['minor']),
      paidCurrency: paid?['currency'] as String?,
    );
  }
  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'amount': amount,
        'created_at': createdAt.toIso8601String(),
        'order_id': orderId,
        if (paidMinor != null) 'paid': {'minor': paidMinor, 'currency': paidCurrency},
      };
  final int id;
  final String kind;
  final int amount;
  final DateTime createdAt;
  final String? orderId;

  /// What a top-up cost, in [paidCurrency]'s smallest unit; null for other kinds.
  final int? paidMinor;
  final String? paidCurrency;
}

/// A currency packs are priced in: its code, symbol and number of decimals.
class PackCurrency {
  const PackCurrency({required this.code, required this.symbol, required this.digits});
  factory PackCurrency.fromJson(Map<String, dynamic> j) =>
      PackCurrency(code: j['code'] as String, symbol: j['symbol'] as String, digits: (j['digits'] as num).toInt());
  Map<String, dynamic> toJson() => {'code': code, 'symbol': symbol, 'digits': digits};
  final String code, symbol;
  final int digits;
}

/// The currencies Vesmo sells in, so a history row can show any of them.
const knownCurrencies = <String, PackCurrency>{
  'NGN': PackCurrency(code: 'NGN', symbol: '₦', digits: 2),
  'KES': PackCurrency(code: 'KES', symbol: 'KSh', digits: 2),
  'GHS': PackCurrency(code: 'GHS', symbol: 'GH₵', digits: 2),
  'ZAR': PackCurrency(code: 'ZAR', symbol: 'R', digits: 2),
  'XOF': PackCurrency(code: 'XOF', symbol: 'CFA', digits: 0),
  'XAF': PackCurrency(code: 'XAF', symbol: 'FCFA', digits: 0),
  'EGP': PackCurrency(code: 'EGP', symbol: 'E£', digits: 2),
  'TZS': PackCurrency(code: 'TZS', symbol: 'TSh', digits: 2),
  'USD': PackCurrency(code: 'USD', symbol: r'$', digits: 2),
};

/// The currency for [code]; an unknown one shows its code with 2 decimals.
PackCurrency currencyFor(String code) => knownCurrencies[code] ?? PackCurrency(code: code, symbol: code, digits: 2);

class Pack {
  Pack({required this.id, required this.name, required this.credits, required this.badge, required this.priceMinor, this.playProductId});
  factory Pack.fromJson(Map<String, dynamic> j) => Pack(
        id: (j['id'] as num).toInt(),
        name: j['name'] as String,
        credits: (j['credits'] as num).toInt(),
        badge: j['badge'] as String? ?? '',
        priceMinor: _in(j['price_minor']),
        playProductId: (j['play'] as Map<String, dynamic>?)?['product_id'] as String?,
      );
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'credits': credits,
        'badge': badge,
        'price_minor': priceMinor,
        if (playProductId != null) 'play': {'product_id': playProductId},
      };
  final int id;
  final String name;
  final int credits;
  final String badge;

  /// The Korapay price in the list's currency, in its smallest unit (kobo,
  /// cents…). Null when the pack is sold only on Google Play here.
  final int? priceMinor;

  /// The pack's Google Play product; null when it isn't sold on Google Play.
  final String? playProductId;
}

/// The packs on sale in one country. No [currency] means no top-ups there.
class PackList {
  PackList({required this.currency, required this.packs, this.korapayInApp = true, this.korapayFeeOnTop = false});
  factory PackList.fromJson(Map<String, dynamic> j) {
    final c = j['currency'] as Map<String, dynamic>?;
    return PackList(
      currency: c == null ? null : PackCurrency.fromJson(c),
      packs: [for (final p in (j['packs'] as List? ?? const [])) Pack.fromJson(p as Map<String, dynamic>)],
      korapayInApp: j['korapay_in_app'] as bool? ?? true,
      korapayFeeOnTop: j['korapay_fee_on_top'] as bool? ?? false,
    );
  }
  Map<String, dynamic> toJson() => {
        'currency': currency?.toJson(),
        'packs': [for (final p in packs) p.toJson()],
        'korapay_in_app': korapayInApp,
        'korapay_fee_on_top': korapayFeeOnTop,
      };
  final PackCurrency? currency;
  final List<Pack> packs;

  /// False when the owner has switched Korapay off in the app.
  final bool korapayInApp;

  /// True when Korapay adds its fee on top of the pack price at checkout.
  final bool korapayFeeOnTop;
}

/// What POST /v1/payments/play answers: the payment and the new balance.
class PlayResult {
  PlayResult({required this.payment, required this.balance});
  factory PlayResult.fromJson(Map<String, dynamic> j) =>
      PlayResult(payment: Payment.fromJson(j), balance: (j['balance'] as num).toInt());
  final Payment payment;
  final int balance;
}

class Payment {
  Payment({required this.id, required this.reference, required this.provider, required this.status, this.creditsGranted, this.checkoutUrl, required this.createdAt});
  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        id: j['payment_id'] as String,
        reference: j['reference'] as String? ?? '',
        provider: j['provider'] as String? ?? '',
        status: j['status'] as String,
        creditsGranted: _in(j['credits_granted']),
        checkoutUrl: j['checkout_url'] as String?,
        createdAt: _t(j['created_at']),
      );
  final String id, reference, provider, status;
  final int? creditsGranted;
  final String? checkoutUrl;
  final DateTime createdAt;
}

/// An app logo from GET /v1/logos/{slug}: a ready-made square tile.
class Logo {
  Logo(this.bytes, {required this.isSvg});
  final Uint8List bytes;
  final bool isSvg;
}

class SupportMessage {
  SupportMessage({required this.id, required this.author, required this.body, required this.at});
  factory SupportMessage.fromJson(Map<String, dynamic> j) => SupportMessage(
        id: (j['id'] as num).toInt(),
        author: j['author'] as String,
        body: j['body'] as String,
        at: _t(j['at']),
      );
  final int id;
  final String author, body;
  final DateTime at;
  bool get fromSupport => author == 'support';
}

class SupportOrderRef {
  SupportOrderRef({required this.id, required this.service, required this.country, required this.status});
  factory SupportOrderRef.fromJson(Map<String, dynamic> j) => SupportOrderRef(
        id: j['id'] as String,
        service: j['service'] as String,
        country: j['country'] as String,
        status: j['status'] as String,
      );
  final String id, service, country, status;
}

/// A help-and-support conversation. `status`: open (waiting for support),
/// answered (support replied), closed.
class SupportThread {
  SupportThread({
    required this.id, required this.topic, required this.status, required this.unread, this.order,
    this.lastMessage, this.messages = const [], required this.createdAt, required this.updatedAt,
  });
  factory SupportThread.fromJson(Map<String, dynamic> j) => SupportThread(
        id: j['id'] as String,
        topic: j['topic'] as String,
        status: j['status'] as String,
        unread: j['unread'] as bool? ?? false,
        order: j['order'] == null ? null : SupportOrderRef.fromJson(j['order'] as Map<String, dynamic>),
        lastMessage: j['last_message'] == null ? null : SupportMessage.fromJson(j['last_message'] as Map<String, dynamic>),
        messages: [for (final m in (j['messages'] as List? ?? const [])) SupportMessage.fromJson(m as Map<String, dynamic>)],
        createdAt: _t(j['created_at']),
        updatedAt: _t(j['updated_at']),
      );
  final String id, topic, status;
  final bool unread;
  final SupportOrderRef? order;
  final SupportMessage? lastMessage;
  final List<SupportMessage> messages;
  final DateTime createdAt, updatedAt;
}

