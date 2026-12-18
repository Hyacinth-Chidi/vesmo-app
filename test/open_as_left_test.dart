import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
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
}
