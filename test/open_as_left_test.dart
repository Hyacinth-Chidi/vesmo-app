import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/providers.dart';
import 'package:vesmo/state/snapshots.dart';

import 'fake_api.dart';
import 'test_app.dart';

// The app opens to how it was left: each screen starts from the copy the
// phone kept, then refreshes it, and says once when there's no connection.

const _wifi = [ConnectivityResult.wifi];
const _none = [ConnectivityResult.none];

/// One failed load of Home, which asks for two lists.
List<Object> _offline() => [ApiException.network(), ApiException.network()];

StreamController<List<ConnectivityResult>> _network() {
  final net = StreamController<List<ConnectivityResult>>.broadcast();
  addTearDown(net.close);
  return net;
}

Future<void> _send(WidgetTester t, StreamController<List<ConnectivityResult>> net, List<ConnectivityResult> r) async {
  net.add(r);
  await t.pump();
}

/// Lets the "no connection" toast leave, without reaching the 10 s retry.
Future<void> _letToastGo(WidgetTester t) async {
  await t.pump(const Duration(seconds: 5));
  await t.pump(const Duration(milliseconds: 600));
  expect(find.byKey(const ValueKey('toast')), findsNothing);
}

Me _ada() => Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: true, balance: 1240);

final _t0 = DateTime.utc(2026, 12, 10, 12, 0, 0);

/// Signed in as Ada on a phone-sized screen, with [saved] numbers on the
/// phone. Signing in replaces the saved copy, so they go in after it.
Future<(FakeVesmoApi, ProviderContainer)> _signedIn(WidgetTester t,
    {List<Order> saved = const [], Stream<List<ConnectivityResult>>? connectivity}) async {
  t.view.physicalSize = const Size(1236, 2745);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final api = FakeVesmoApi()..signIn(_ada());
  final c = testContainer(api, clock: () => _t0, connectivity: connectivity);
  await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
  if (saved.isNotEmpty) c.read(snapshotsProvider).saveOrders(saved);
  return (api, c);
}

/// [n] failed calls in a row for want of a connection.
List<Object> _down([int n = 6]) => [for (var i = 0; i < n; i++) ApiException.network()];

/// Number o1, waiting for its code (or holding [sms]) for 10 more minutes.
Order _number({List<Sms> sms = const [], DateTime? expiresAt}) =>
    testOrder(id: 'o1', expiresAt: expiresAt ?? _t0.add(const Duration(minutes: 10)), sms: sms);

int _orderCalls(FakeVesmoApi a) => a.calls.where((c) => c == 'order(o1)').length;

Future<void> _openNumber(WidgetTester t, ProviderContainer c) async {
  await pumpApp(t, c, location: '/order/o1');
  await t.pump();
  await t.pump();
}

Service _telegram() => Service(slug: 'telegram', name: 'Telegram', fromCredits: 114, inStock: true, countryCount: 21, popular: false);

void main() {
  testWidgets('offline, home shows the saved apps list and says once that it is offline', (t) async {
    final api = FakeVesmoApi()
      ..services_ = sampleApps()
      ..errors['services'] = _offline();
    final c = testContainer(api);
    c.read(snapshotsProvider).saveServices(sampleApps(), popular: false);
    await pumpApp(t, c);
    await t.pumpAndSettle();
    expect(find.text('WhatsApp'), findsWidgets);
    expect(find.byKey(const ValueKey('toast')), findsOneWidget);
    expect(find.text('Try again'), findsNothing, reason: 'the saved list stays on screen');
    await _letToastGo(t);
  });

  testWidgets('home saves the apps list it loads', (t) async {
    final store = MemorySnapshotStore();
    final api = FakeVesmoApi()..services_ = sampleApps();
    await pumpApp(t, testContainer(api, snapshots: store));
    await t.pumpAndSettle();
    expect(store.values['services.all'], contains('WhatsApp'));
    expect(store.values['services.popular'], contains('WhatsApp'));
  });

  testWidgets('home reloads by itself when the connection comes back', (t) async {
    final net = _network();
    final api = FakeVesmoApi()
      ..services_ = [...sampleApps(), _telegram()]
      ..errors['services'] = _offline();
    final c = testContainer(api, connectivity: net.stream);
    c.read(snapshotsProvider).saveServices(sampleApps(), popular: false);
    await pumpApp(t, c);
    await t.pumpAndSettle();
    expect(find.text('WhatsApp'), findsWidgets, reason: 'the saved list shows while offline');
    expect(find.text('Telegram'), findsNothing);
    await _send(t, net, _none);
    await _send(t, net, _wifi);
    await t.pumpAndSettle();
    expect(find.text('Telegram'), findsOneWidget, reason: 'the fresh list replaced the saved one');
    await _letToastGo(t);
  });

  testWidgets('offline, a long saved list still says so and reloads by itself', (t) async {
    // The list only builds what is near the screen: the retry must not sit
    // at its far end.
    final net = _network();
    final many = [
      for (var i = 0; i < 60; i++)
        Service(slug: 'app$i', name: 'App $i', fromCredits: 99, inStock: true, countryCount: 3, popular: false),
    ];
    final api = FakeVesmoApi()
      ..services_ = [...many, _telegram()]
      ..errors['services'] = _offline();
    final c = testContainer(api, connectivity: net.stream);
    c.read(snapshotsProvider).saveServices(many, popular: false);
    await pumpApp(t, c);
    await t.pumpAndSettle();
    expect(find.text('App 0'), findsOneWidget);
    expect(find.byKey(const ValueKey('toast')), findsOneWidget);
    await _send(t, net, _none);
    await _send(t, net, _wifi);
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('services')).length, 4, reason: 'one reload of both lists');
    await _letToastGo(t);
  });

  testWidgets('offline, saved numbers waiting for a code show on home', (t) async {
    final api = FakeVesmoApi()
      ..services_ = sampleApps()
      ..signIn(_ada());
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    c.read(snapshotsProvider)
      ..saveServices(sampleApps(), popular: false)
      ..saveOrders([testOrder(service: 'whatsapp')]);
    api
      ..errors['services'] = _offline()
      ..errors['orders'] = [for (var i = 0; i < 4; i++) ApiException.network()];
    await pumpApp(t, c);
    await t.pumpAndSettle();
    expect(find.text('1 waiting for a code'), findsOneWidget);
    await _letToastGo(t);
  });

  testWidgets('offline, My numbers shows the saved numbers', (t) async {
    final (api, c) = await _signedIn(t, saved: [_number(), testOrder(id: 'o2', status: 'REFUNDED', service: 'telegram')]);
    api.errors['orders'] = _down();
    await pumpApp(t, c, location: '/orders');
    await t.pumpAndSettle();
    expect(find.text('Waiting for code'), findsOneWidget);
    expect(find.text('Refunded'), findsOneWidget);
    expect(find.text('Try again'), findsNothing, reason: 'the saved numbers stay on screen');
    expect(find.byKey(const ValueKey('toast')), findsOneWidget);
    await _letToastGo(t);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('offline with nothing saved, My numbers says so in a toast', (t) async {
    // Both of its requests fail: the screen must still see "no connection"
    // inside the error that waiting on both of them throws.
    final (api, c) = await _signedIn(t);
    api.errors['orders'] = _down();
    await pumpApp(t, c, location: '/orders');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('toast')), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Something went wrong. Please try again.'), findsNothing);
    await _letToastGo(t);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('My numbers saves what it loads', (t) async {
    final (api, c) = await _signedIn(t);
    api.orders_ = [_number(), testOrder(id: 'o2', status: 'REFUNDED')];
    await pumpApp(t, c, location: '/orders');
    await t.pumpAndSettle();
    expect(c.read(snapshotsProvider).orders?.map((o) => o.id).toList(), ['o1', 'o2']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('offline, a saved number opens with its last code and number', (t) async {
    final (api, c) = await _signedIn(t, saved: [_number(sms: [testSms('482913')])]);
    api.errors['order'] = _down();
    await _openNumber(t, c);
    expect(find.text('482913'), findsOneWidget);
    expect(find.text('+44 7700 900461'), findsOneWidget);
    expect(find.text('Try again'), findsNothing, reason: 'the saved number stays on screen');
    await _letToastGo(t);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('offline, the number screen stops asking every 3 seconds', (t) async {
    final net = _network();
    final (api, c) = await _signedIn(t, saved: [_number()], connectivity: net.stream);
    api
      ..errors['order'] = _down(1)
      ..orderReplies = {'o1': [_number(sms: [testSms('482913')])]};
    await _openNumber(t, c);
    await t.pump(const Duration(seconds: 9));
    expect(_orderCalls(api), 1, reason: 'no asking every 3 seconds while offline');
    await _send(t, net, _none);
    await _send(t, net, _wifi);
    await t.pump();
    await t.pump();
    expect(_orderCalls(api), 2, reason: 'the connection came back');
    expect(find.text('482913'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a saved number past its expiry shows 0:00', (t) async {
    final (api, c) = await _signedIn(t, saved: [_number(expiresAt: _t0.subtract(const Duration(minutes: 2)))]);
    api.errors['order'] = _down();
    await _openNumber(t, c);
    expect(find.text('0:00'), findsOneWidget);
    await _letToastGo(t);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the number screen saves the latest copy', (t) async {
    final (api, c) = await _signedIn(t, saved: [_number()]);
    api.orderReplies = {'o1': [_number(sms: [testSms('482913')])]};
    await _openNumber(t, c);
    expect(c.read(snapshotsProvider).order('o1')?.sms, isNotEmpty);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a number cancelled on its screen is saved as refunded', (t) async {
    final (api, c) = await _signedIn(t, saved: [_number()]);
    api.orderReplies = {'o1': [_number()]};
    await _openNumber(t, c);
    api.actionResult = testOrder(id: 'o1', status: 'REFUNDED', expiresAt: _t0.add(const Duration(minutes: 10)), canCancel: false);
    await t.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.widgetWithText(FilledButton, 'Cancel number'));
    await t.pump();
    await t.pump();
    expect(c.read(snapshotsProvider).order('o1')?.status, 'REFUNDED', reason: "it mustn't reopen as waiting");
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('numbers that arrive after signing out are not saved', (t) async {
    final (api, c) = await _signedIn(t);
    api
      ..orders_ = [_number()]
      ..gates['orders'] = Completer<void>();
    await pumpApp(t, c, location: '/orders');
    await t.pump();
    await c.read(sessionProvider.notifier).signOut();
    api.gates['orders']!.complete();
    await t.pumpAndSettle();
    expect(c.read(snapshotsProvider).orders, isNull, reason: 'the next account must not open to them');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a number that arrives after signing out is not saved', (t) async {
    final (api, c) = await _signedIn(t);
    api
      ..orderReplies = {'o1': [_number()]}
      ..gates['order'] = Completer<void>();
    await _openNumber(t, c);
    await c.read(sessionProvider.notifier).signOut();
    api.gates['order']!.complete();
    await t.pump();
    await t.pump();
    expect(c.read(snapshotsProvider).order('o1'), isNull, reason: 'the next account must not open to it');
    await t.pumpWidget(const SizedBox());
  });
}
