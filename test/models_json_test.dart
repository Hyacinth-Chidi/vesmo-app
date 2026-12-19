import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vesmo/api/vesmo_api.dart';

import 'fake_api.dart';

/// What a saved copy goes through: encoded to text, then read back.
Map<String, dynamic> saved(Map<String, dynamic> json) => jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

void expectSameSms(Sms back, Sms s) {
  expect(back.sender, s.sender);
  expect(back.text, s.text);
  expect(back.code, s.code);
  expect(back.receivedAt, s.receivedAt);
}

void main() {
  test('Service comes back the same from its saved JSON', () {
    for (final s in [
      Service(slug: 'whatsapp', name: 'WhatsApp', fromCredits: null, inStock: true, countryCount: 38, popular: true),
      Service(slug: 'telegram', name: 'Telegram', fromCredits: 114, inStock: false, countryCount: 0, popular: false),
    ]) {
      final back = Service.fromJson(saved(s.toJson()));
      expect(back.slug, s.slug);
      expect(back.name, s.name);
      expect(back.fromCredits, s.fromCredits);
      expect(back.inStock, s.inStock);
      expect(back.countryCount, s.countryCount);
      expect(back.popular, s.popular);
    }
  });

  test('Sms comes back the same from its saved JSON', () {
    final s = testSms('482913');
    expectSameSms(Sms.fromJson(saved(s.toJson())), s);
  });

  test('Order comes back the same from its saved JSON', () {
    for (final o in [
      Order(
        id: 'o1', service: 'whatsapp', country: 'england', countryIso: 'GB', credits: 302, status: 'ACTIVE',
        phone: '+447700900461', expiresAt: DateTime.utc(2026, 12, 18, 10, 16, 48), createdAt: DateTime.utc(2026, 12, 18, 10), needsReview: true,
        canCancel: true, sms: [testSms('482913'), testSms('', text: 'Welcome to WhatsApp')],
      ),
      Order(
        id: 'o2', service: 'telegram', country: 'usa', credits: 114, status: 'REFUNDED', phone: '',
        expiresAt: null, createdAt: DateTime(2026, 12, 10, 12), needsReview: false, canCancel: false, sms: const [],
      ),
    ]) {
      final back = Order.fromJson(saved(o.toJson()));
      expect(back.id, o.id);
      expect(back.service, o.service);
      expect(back.country, o.country);
      expect(back.countryIso, o.countryIso);
      expect(back.credits, o.credits);
      expect(back.status, o.status);
      expect(back.phone, o.phone);
      expect(back.expiresAt, o.expiresAt);
      expect(back.createdAt, o.createdAt);
      expect(back.needsReview, o.needsReview);
      expect(back.canCancel, o.canCancel);
      expect(back.sms.length, o.sms.length);
      for (var i = 0; i < o.sms.length; i++) {
        expectSameSms(back.sms[i], o.sms[i]);
      }
    }
  });

  // Orders saved on the phone before the server sent country codes, and
  // replies from an older server, have no country_iso: no code, no flag.
  test('Order without country_iso reads as no code', () {
    final o = Order.fromJson({
      'id': 'o9', 'service': 'tiktok', 'country': 'usa', 'credits': 158, 'status': 'COMPLETED', 'phone': '+12025550143',
      'created_at': '2026-12-10T12:00:00.000', 'sms': const [],
    });
    expect(o.countryIso, '');
  });

  test('Me comes back the same from its saved JSON', () {
    final me = Me(id: 'u1', email: 'ada@example.com', name: 'Ada', emailVerified: true, balance: 1240, supportUnread: 2);
    final back = Me.fromJson(saved(me.toJson()));
    expect(back.id, 'u1');
    expect(back.email, 'ada@example.com');
    expect(back.name, 'Ada');
    expect(back.emailVerified, isTrue);
    expect(back.balance, 1240);
    expect(back.supportUnread, 2);
  });

  test('LedgerEntry comes back the same from its saved JSON', () {
    for (final e in [
      LedgerEntry(id: 7, kind: 'TOPUP', amount: 330, createdAt: DateTime.utc(2026, 12, 18, 9), orderId: 'o9',
          paidMinor: 499900, paidCurrency: 'NGN'),
      LedgerEntry(id: 8, kind: 'PURCHASE', amount: -302, createdAt: DateTime(2026, 12, 18, 9, 5)),
    ]) {
      final back = LedgerEntry.fromJson(saved(e.toJson()));
      expect(back.id, e.id);
      expect(back.kind, e.kind);
      expect(back.amount, e.amount);
      expect(back.createdAt, e.createdAt);
      expect(back.orderId, e.orderId);
      expect(back.paidMinor, e.paidMinor);
      expect(back.paidCurrency, e.paidCurrency);
    }
  });

  test('PackCurrency comes back the same from its saved JSON', () {
    final back = PackCurrency.fromJson(saved(currencyFor('XOF').toJson()));
    expect(back.code, 'XOF');
    expect(back.symbol, 'CFA');
    expect(back.digits, 0);
  });

  test('Pack comes back the same from its saved JSON', () {
    for (final p in [
      Pack(id: 3, name: '330 vCredits', credits: 330, badge: 'Best value', priceMinor: null, playProductId: 'pack_330'),
      Pack(id: 1, name: '65 vCredits', credits: 65, badge: '', priceMinor: 99900, playProductId: null),
    ]) {
      final back = Pack.fromJson(saved(p.toJson()));
      expect(back.id, p.id);
      expect(back.name, p.name);
      expect(back.credits, p.credits);
      expect(back.badge, p.badge);
      expect(back.priceMinor, p.priceMinor);
      expect(back.playProductId, p.playProductId);
    }
  });

  test('PackList comes back the same from its saved JSON', () {
    final none = PackList(currency: null, packs: [Pack(id: 3, name: '330 vCredits', credits: 330, badge: '', priceMinor: null, playProductId: 'pack_330')],
        korapayInApp: false, korapayFeeOnTop: true);
    final back = PackList.fromJson(saved(none.toJson()));
    expect(back.currency, isNull);
    expect(back.packs.single.playProductId, 'pack_330');
    expect(back.korapayInApp, isFalse);
    expect(back.korapayFeeOnTop, isTrue);

    final naira = PackList(currency: currencyFor('NGN'), packs: const []);
    final back2 = PackList.fromJson(saved(naira.toJson()));
    expect(back2.currency?.code, 'NGN');
    expect(back2.currency?.symbol, '₦');
    expect(back2.packs, isEmpty);
    expect(back2.korapayInApp, isTrue);
    expect(back2.korapayFeeOnTop, isFalse);
  });
}
