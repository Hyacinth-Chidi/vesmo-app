import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/providers.dart';
import 'package:vesmo/state/snapshots.dart';

import 'fake_api.dart';
import 'test_app.dart';

Me me({bool verified = true}) => Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: verified, balance: 1240);

/// The profile as the phone saved it last time: an older balance than the server's.
Me savedMe({String id = 'u1'}) => Me(id: id, email: 'a@x.com', name: 'Ada', emailVerified: true, balance: 900);

/// A saved copy of the screens holding [profile] and [orders].
MemorySnapshotStore savedCopy({Me? profile, List<Order> orders = const []}) {
  final store = MemorySnapshotStore();
  final snaps = Snapshots(store);
  if (profile != null) snaps.saveMe(profile);
  if (orders.isNotEmpty) snaps.saveOrders(orders);
  return store;
}

void main() {
  test('restoresSessionFromStoredToken', () async {
    final api = FakeVesmoApi()..me_ = me();
    final c = testContainer(api, store: MemoryTokenStore('r1'));
    await c.read(sessionProvider.notifier).restore();
    final s = c.read(sessionProvider);
    expect(api.calls, containsAllInOrder(['restore(r1)', 'me']));
    expect(s.signedIn, isTrue);
    expect(s.me?.balance, 1240);
    expect(s.restoring, isFalse);
  });

  test('no stored token means guest', () async {
    final api = FakeVesmoApi();
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).restore();
    expect(c.read(sessionProvider).signedIn, isFalse);
    expect(api.calls, isEmpty);
  });

  test('signOutClearsEverything', () async {
    final api = FakeVesmoApi()..signIn(me());
    final store = MemoryTokenStore('r1');
    final c = testContainer(api, store: store);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'password123');
    await c.read(sessionProvider.notifier).signOut();
    expect(api.calls, contains('logout'));
    expect(store.value, isNull);
    expect(c.read(sessionProvider).signedIn, isFalse);
    expect(c.read(snapshotsProvider).me, isNull);
  });

  test('signedOutNoticeShown', () async {
    final api = FakeVesmoApi()..signIn(me());
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'password123');
    api.fireSignedOut();
    final s = c.read(sessionProvider);
    expect(s.signedIn, isFalse);
    expect(s.notice, 'You were signed out. Please sign in again.');
  });

  test('sign-in uses the profile in the answer: no second trip', () async {
    final api = FakeVesmoApi()..me_ = me();
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    expect(c.read(sessionProvider).me?.name, 'Ada');
    expect(api.calls.where((x) => x == 'me'), isEmpty, reason: 'the profile came with the tokens');
  });

  test('an older server without the profile: one more trip for it', () async {
    final api = FakeVesmoApi()
      ..me_ = me()
      ..profileWithSignIn = false;
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    expect(c.read(sessionProvider).me?.name, 'Ada');
    expect(api.calls, contains('me'));
  });

  test('opens signed in from the saved profile before the server answers', () async {
    final api = FakeVesmoApi()..me_ = me();
    api.gates['restore'] = Completer<void>();
    final c = testContainer(api, store: MemoryTokenStore('r1'), snapshots: savedCopy(profile: savedMe()));
    final session = c.read(sessionProvider.notifier);
    await session.restoreSaved();
    expect(c.read(sessionProvider).signedIn, isTrue);
    expect(c.read(sessionProvider).me?.balance, 900);
    expect(api.calls, isEmpty, reason: 'the saved copy needs no trip to the server');

    final done = session.restore();
    api.gates['restore']!.complete();
    await done;
    expect(c.read(sessionProvider).me?.balance, 1240);
    expect(c.read(sessionProvider).restoring, isFalse);
    expect(c.read(snapshotsProvider).me?.balance, 1240);
  });

  test('offline launch keeps the saved profile', () async {
    final api = FakeVesmoApi()
      ..me_ = me()
      ..errors['restore'] = [ApiException.network()];
    final tokens = MemoryTokenStore('r1');
    final c = testContainer(api, store: tokens, snapshots: savedCopy(profile: savedMe()));
    addTearDown(c.dispose);
    await c.read(sessionProvider.notifier).restore();
    final s = c.read(sessionProvider);
    expect(s.signedIn, isTrue);
    expect(s.me?.balance, 900);
    expect(s.restoring, isFalse);
    expect(tokens.value, 'r1');
  });

  test('a refused sign-in signs out and wipes the copy', () async {
    final api = FakeVesmoApi()..errors['restore'] = [ApiException(401, 'signed_out', 'Please sign in again.')];
    final tokens = MemoryTokenStore('r1');
    final store = savedCopy(profile: savedMe(), orders: [testOrder()]);
    Snapshots(store).saveServices(sampleApps(), popular: false);
    final c = testContainer(api, store: tokens, snapshots: store);
    await c.read(sessionProvider.notifier).restore();
    expect(c.read(sessionProvider).signedIn, isFalse);
    expect(tokens.value, isNull);
    final snaps = c.read(snapshotsProvider);
    expect(snaps.me, isNull);
    expect(snaps.orders, isNull);
    expect(snaps.services(popular: false), isNotNull, reason: 'the apps list is no one\'s secret');
    expect(store.values.keys, ['services.all']);
  });

  testWidgets('offline launch without a saved profile signs in when the connection comes back', (t) async {
    final net = StreamController<List<ConnectivityResult>>.broadcast();
    addTearDown(net.close);
    final api = FakeVesmoApi()
      ..me_ = me()
      ..errors['restore'] = [ApiException.network()];
    final c = testContainer(api, store: MemoryTokenStore('r1'), connectivity: net.stream);
    addTearDown(c.dispose);
    await c.read(sessionProvider.notifier).restore();
    expect(c.read(sessionProvider).signedIn, isFalse);

    net.add([ConnectivityResult.none]);
    await t.pump();
    net.add([ConnectivityResult.wifi]);
    await t.pump();
    await t.pump();
    expect(c.read(sessionProvider).signedIn, isTrue);
    expect(c.read(sessionProvider).me?.balance, 1240);
  });

  testWidgets('offline launch retries after 10 seconds with no word from the phone', (t) async {
    final api = FakeVesmoApi()
      ..me_ = me()
      ..errors['restore'] = [ApiException.network()];
    final c = testContainer(api, store: MemoryTokenStore('r1'));
    addTearDown(c.dispose);
    await c.read(sessionProvider.notifier).restore();
    expect(c.read(sessionProvider).signedIn, isFalse);

    await t.pump(const Duration(seconds: 9));
    expect(c.read(sessionProvider).signedIn, isFalse);
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(c.read(sessionProvider).signedIn, isTrue);
  });

  test('sign-in replaces the saved copy', () async {
    final api = FakeVesmoApi()..me_ = me();
    final store = savedCopy(profile: savedMe(id: 'u0'), orders: [testOrder()]);
    final c = testContainer(api, snapshots: store);
    await c.read(snapshotsProvider).load();
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    final snaps = c.read(snapshotsProvider);
    expect(snaps.orders, isNull);
    expect(snaps.me?.id, 'u1');
    expect(store.values.keys, isNot(contains('orders')));
  });

  test('a different account behind the saved token wipes the old copy', () async {
    final api = FakeVesmoApi()..me_ = me();
    final store = savedCopy(profile: savedMe(id: 'u0'), orders: [testOrder()]);
    final c = testContainer(api, store: MemoryTokenStore('r1'), snapshots: store);
    await c.read(sessionProvider.notifier).restore();
    final snaps = c.read(snapshotsProvider);
    expect(snaps.orders, isNull);
    expect(snaps.me?.id, 'u1');
    expect(c.read(sessionProvider).me?.id, 'u1');
  });

  test('refreshMe saves the profile', () async {
    final api = FakeVesmoApi()..signIn(me());
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    api.me_ = Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: true, balance: 2000);
    await c.read(sessionProvider.notifier).refreshMe();
    expect(c.read(snapshotsProvider).me?.balance, 2000);
  });

  test('refreshMe before the server check runs the check', () async {
    final api = FakeVesmoApi()
      ..me_ = me()
      ..errors['restore'] = [ApiException.network()];
    final c = testContainer(api, store: MemoryTokenStore('r1'), snapshots: savedCopy(profile: savedMe()));
    addTearDown(c.dispose);
    await c.read(sessionProvider.notifier).restore();
    expect(c.read(sessionProvider).me?.balance, 900);

    api.calls.clear();
    await c.read(sessionProvider.notifier).refreshMe();
    expect(api.calls, ['restore(r1)', 'me']);
    expect(c.read(sessionProvider).me?.balance, 1240);
  });

  test('deleting the account wipes the copy', () async {
    final api = FakeVesmoApi()..signIn(me());
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    c.read(snapshotsProvider).saveOrders([testOrder()]);
    await c.read(sessionProvider.notifier).deleteAccount('password123');
    expect(c.read(snapshotsProvider).me, isNull);
    expect(c.read(snapshotsProvider).orders, isNull);
  });

  test('being signed out by the server wipes the copy', () async {
    final api = FakeVesmoApi()..signIn(me());
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    c.read(snapshotsProvider).saveOrders([testOrder()]);
    api.fireSignedOut();
    expect(c.read(snapshotsProvider).me, isNull);
    expect(c.read(snapshotsProvider).orders, isNull);
  });
}
