import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/snapshots.dart';

import 'fake_api.dart';
import 'test_app.dart';

Me ada({String id = 'u1', int balance = 900}) =>
    Me(id: id, email: 'ada@example.com', name: 'Ada', emailVerified: true, balance: balance);

PackList nairaPacks() => PackList(
      currency: currencyFor('NGN'),
      packs: [Pack(id: 1, name: '65 vCredits', credits: 65, badge: '', priceMinor: 99900, playProductId: 'pack_65')],
    );

LedgerEntry topUp() => LedgerEntry(id: 7, kind: 'TOPUP', amount: 330, createdAt: DateTime.utc(2026, 12, 18, 9),
    paidMinor: 499900, paidCurrency: 'NGN');

/// A store that throws when read (a phone restored from a backup), or never answers.
class BrokenSnapshotStore implements SnapshotStore {
  BrokenSnapshotStore({this.hang = false});
  final bool hang;
  @override
  Future<Map<String, String>> readAll() =>
      hang ? Completer<Map<String, String>>().future : Future.error(Exception('the key is gone'));
  @override
  Future<void> write(String key, String? value) async {}
}

void main() {
  test('saved copies come back after a restart', () async {
    final store = MemorySnapshotStore();
    Snapshots(store)
      ..saveMe(ada())
      ..saveServices(sampleApps(), popular: false)
      ..saveServices([Service(slug: 'telegram', name: 'Telegram', inStock: true, countryCount: 21, popular: true)], popular: true)
      ..saveOrders([testOrder(id: 'o1', sms: [testSms('482913')])])
      ..savePacks('NG', nairaPacks())
      ..saveLedger([topUp()]);

    final again = Snapshots(store);
    await again.load();
    expect(again.me?.balance, 900);
    expect(again.services(popular: false)?.single.name, 'WhatsApp');
    expect(again.services(popular: true)?.single.name, 'Telegram');
    expect(again.orders?.single.firstCode, '482913');
    expect(again.order('o1')?.phone, '+447700900461');
    expect(again.packs('NG')?.packs.single.credits, 65);
    expect(again.ledger?.single.paidMinor, 499900);
  });

  test('clearAccount keeps only the apps list', () async {
    final store = MemorySnapshotStore();
    final snaps = Snapshots(store)
      ..saveMe(ada())
      ..saveServices(sampleApps(), popular: false)
      ..saveOrders([testOrder()])
      ..savePacks('NG', nairaPacks())
      ..saveLedger([topUp()])
      ..clearAccount();
    expect(snaps.me, isNull);
    expect(snaps.orders, isNull);
    expect(store.values.keys, ['services.all']);

    final again = Snapshots(store);
    await again.load();
    expect(again.me, isNull);
    expect(again.orders, isNull);
    expect(again.packs('NG'), isNull);
    expect(again.ledger, isNull);
    expect(again.services(popular: false)?.single.slug, 'whatsapp');
  });

  test('a copy that cannot be read is ignored', () async {
    final snaps = Snapshots(MemorySnapshotStore({'me': '{not json', 'orders': '[{"id": 1}]'}));
    await snaps.load();
    expect(snaps.me, isNull);
    expect(snaps.orders, isNull);
    expect(snaps.order('o1'), isNull);
  });

  test('an unreadable store gives an empty copy', () async {
    final snaps = Snapshots(BrokenSnapshotStore());
    await snaps.load();
    expect(snaps.me, isNull);
    expect(snaps.services(popular: false), isNull);
  });

  testWidgets('a store that never answers gives up after 2 seconds', (t) async {
    final snaps = Snapshots(BrokenSnapshotStore(hang: true));
    var done = false;
    unawaited(snaps.load().then((_) => done = true));
    await t.pump(const Duration(milliseconds: 1900));
    expect(done, isFalse);
    await t.pump(const Duration(milliseconds: 200));
    expect(done, isTrue);
    expect(snaps.me, isNull);
  });

  test('packs saved for another country are not returned', () {
    final snaps = Snapshots(MemorySnapshotStore())..savePacks('NG', nairaPacks());
    expect(snaps.packs('KE'), isNull);
    expect(snaps.packs('NG')?.currency?.code, 'NGN');
  });

  test('saveOrder replaces the saved order with the same id', () {
    final snaps = Snapshots(MemorySnapshotStore())
      ..saveOrders([testOrder(id: 'o1'), testOrder(id: 'o2', status: 'REFUNDED')])
      ..saveOrder(testOrder(id: 'o1', sms: [testSms('482913')]));
    expect(snaps.orders!.map((o) => o.id), ['o1', 'o2']);
    expect(snaps.order('o1')!.firstCode, '482913');

    snaps.saveOrder(testOrder(id: 'o3'));
    expect(snaps.orders!.map((o) => o.id), ['o3', 'o1', 'o2']);
  });

  test('saveOrders keeps active numbers and the last 50 others', () {
    final snaps = Snapshots(MemorySnapshotStore())
      ..saveOrders([
        testOrder(id: 'a1'),
        testOrder(id: 'a2'),
        for (var i = 0; i < 60; i++) testOrder(id: 'h$i', status: 'REFUNDED'),
      ]);
    final ids = snaps.orders!.map((o) => o.id).toList();
    expect(ids, hasLength(52));
    expect(ids.take(2), ['a1', 'a2']);
    expect(ids.last, 'h49');
  });

  test('an unchanged copy is not written again', () {
    final store = MemorySnapshotStore();
    Snapshots(store)
      ..saveMe(ada())
      ..saveMe(ada());
    expect(store.writes, ['me']);
  });
}
