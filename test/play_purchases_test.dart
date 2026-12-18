import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/play_billing.dart';
import 'package:vesmo/state/play_purchases.dart';
import 'package:vesmo/state/providers.dart';

import 'fake_api.dart';
import 'fake_play_billing.dart';
import 'test_app.dart';

Me ada([int balance = 1240]) => Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: true, balance: balance);

PlayUpdate update(PlayStatus status, {String token = 'tok1', String? error}) =>
    PlayUpdate(productId: 'pack_330', token: token, status: status, error: error);

/// The server's answer: [status] for the payment, and the balance after it.
PlayResult answer(int balance, {String status = 'succeeded'}) => PlayResult(
      payment: Payment(
        id: 'p1', reference: 'VSM1', provider: 'play', status: status,
        creditsGranted: status == 'succeeded' ? 330 : null, createdAt: DateTime(2026, 12, 18, 12),
      ),
      balance: balance,
    );

class Rig {
  Rig(this.c, this.api, this.play);
  final ProviderContainer c;
  final FakeVesmoApi api;
  final FakePlayBilling play;
  final events = <PlayEvent>[];
  PlayPurchases get purchases => c.read(playPurchasesProvider.notifier);
}

/// Ada, with 1,240 V, and Google Play listening. Signed out when [signedIn] is false.
Future<Rig> rig({bool signedIn = true}) async {
  final api = FakeVesmoApi()..me_ = ada();
  final play = FakePlayBilling(isAvailable: true);
  final c = testContainer(api, play: play);
  addTearDown(c.dispose);
  final r = Rig(c, api, play);
  c.listen<PlayEvent?>(playPurchasesProvider, (_, e) {
    if (e != null) r.events.add(e);
  });
  if (signedIn) await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
  r.purchases.start();
  await pumpEventQueue();
  return r;
}

void main() {
  test('a purchase is sent to the server, then completed', () async {
    final r = await rig();
    r.api.playResult = answer(1570);
    r.api.me_ = ada(1570);
    r.play.emit([update(PlayStatus.purchased)]);
    await pumpEventQueue();
    expect(r.api.playCalls, [('pack_330', 'tok1')]);
    expect(r.play.completed, ['tok1']);
    expect(r.events, [isA<PlayReceived>().having((e) => e.credits, 'credits', 330)]);
    expect(r.c.read(sessionProvider).me!.balance, 1570, reason: 'the balance is fetched again');
  });

  test('a purchase for another account is not completed', () async {
    final r = await rig();
    r.api.playError = ApiException(403, 'purchase_mismatch', 'This purchase belongs to another account.');
    r.play.emit([update(PlayStatus.purchased)]);
    await pumpEventQueue();
    expect(r.play.completed, isEmpty);
    expect(r.events, [isA<PlayOtherAccount>()]);
  });

  test('a restored purchase that was already credited shows nothing', () async {
    final r = await rig();
    r.api.playResult = answer(1240);
    r.play.emit([update(PlayStatus.restored)]);
    await pumpEventQueue();
    expect(r.play.completed, ['tok1']);
    expect(r.events, isEmpty);
  });

  test('a network failure leaves the purchase for later', () async {
    final r = await rig();
    r.api.playError = ApiException.network();
    r.play.emit([update(PlayStatus.purchased)]);
    await pumpEventQueue();
    expect(r.play.completed, isEmpty);
    expect(r.events, isEmpty);

    r.api.playError = null;
    r.api.playResult = answer(1570);
    await r.purchases.restore();
    await pumpEventQueue();
    expect(r.api.playCalls, [('pack_330', 'tok1'), ('pack_330', 'tok1')]);
    expect(r.play.completed, ['tok1']);
    expect(r.events, [isA<PlayReceived>()]);
  });

  test('a purchase the server still holds as pending is not finished', () async {
    final r = await rig();
    r.api.playResult = answer(1240, status: 'pending');
    r.play.emit([update(PlayStatus.purchased)]);
    await pumpEventQueue();
    expect(r.play.completed, isEmpty);
    expect(r.events, [isA<PlayPending>()]);
  });

  test('a pending purchase says pending and is not sent', () async {
    final r = await rig();
    r.play.emit([update(PlayStatus.pending)]);
    await pumpEventQueue();
    expect(r.api.playCalls, isEmpty);
    expect(r.events, [isA<PlayPending>()]);
  });

  test('a Google error names Google Play and restores', () async {
    final r = await rig();
    final before = r.play.restores;
    r.play.emit([update(PlayStatus.error, token: '', error: 'BillingResponse.error')]);
    await pumpEventQueue();
    expect(r.events, [isA<PlayFailed>().having((e) => e.message, 'message', contains('Google Play'))]);
    expect(r.play.restores, before + 1);
  });

  test('a cancelled purchase does nothing', () async {
    final r = await rig();
    r.play.emit([update(PlayStatus.canceled)]);
    await pumpEventQueue();
    expect(r.api.playCalls, isEmpty);
    expect(r.play.completed, isEmpty);
    expect(r.events, isEmpty);
  });

  test('updates while signed out are left for later', () async {
    final r = await rig(signedIn: false);
    expect(r.play.restores, 0);
    r.play.emit([update(PlayStatus.purchased)]);
    await pumpEventQueue();
    expect(r.api.playCalls, isEmpty);

    r.api.playResult = answer(1570);
    await r.c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    await pumpEventQueue();
    expect(r.play.restores, 1);
    expect(r.api.playCalls, [('pack_330', 'tok1')]);
    expect(r.play.completed, ['tok1']);
  });

  test('buying passes the public ID as the account ID', () async {
    final r = await rig();
    await r.purchases.buy(PlayProduct(id: 'pack_330', price: '₦4,999'));
    expect(r.play.bought, [('pack_330', 'u1')]);
  });

  test("Google Play refusing to open its checkout names Google Play", () async {
    final r = await rig();
    r.play.buyError = PlatformException(code: 'unavailable');
    await r.purchases.buy(PlayProduct(id: 'pack_330', price: '₦4,999'));
    await pumpEventQueue();
    expect(r.events, [isA<PlayFailed>().having((e) => e.message, 'message', contains('Google Play'))]);
  });

  test('the same token arriving twice is sent once', () async {
    final r = await rig();
    r.api.playResult = answer(1570);
    r.play.emit([update(PlayStatus.purchased), update(PlayStatus.restored)]);
    await pumpEventQueue();
    expect(r.api.playCalls, hasLength(1));
    expect(r.play.completed, ['tok1']);
  });
}
