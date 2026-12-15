import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/providers.dart';

import 'fake_api.dart';
import 'test_app.dart';

/// Loading shows a skeleton shaped like what's coming, never a spinner.
Future<void> expectSkeleton(WidgetTester t) async {
  expect(find.bySemanticsLabel('Loading'), findsOneWidget);
  expect(find.byType(CircularProgressIndicator), findsNothing);
}

Future<FakeVesmoApi> signedIn(WidgetTester t, String location, void Function(FakeVesmoApi) prepare) async {
  final a = FakeVesmoApi()..signIn(Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: true, balance: 500));
  prepare(a);
  final c = testContainer(a);
  await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
  await pumpApp(t, c, location: location);
  await t.pump();
  await t.pump();
  return a;
}

void main() {
  testWidgets('home shows skeleton rows while the apps load', (t) async {
    final gate = Completer<void>();
    final api = FakeVesmoApi()
      ..services_ = sampleApps()
      ..gates['services'] = gate;
    await pumpApp(t, testContainer(api));
    await t.pump();
    await expectSkeleton(t);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.text('WhatsApp'), findsWidgets);
    expect(find.bySemanticsLabel('Loading'), findsNothing);
  });

  testWidgets('a service shows skeleton rows while its countries load', (t) async {
    final gate = Completer<void>();
    final api = FakeVesmoApi()
      ..services_ = sampleApps()
      ..gates['countries'] = gate;
    await pumpApp(t, testContainer(api), location: '/service/whatsapp');
    await t.pump();
    await expectSkeleton(t);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading'), findsNothing);
  });

  testWidgets('my numbers shows skeleton rows while orders load', (t) async {
    final gate = Completer<void>();
    await signedIn(t, '/orders', (a) => a.gates['orders'] = gate);
    await expectSkeleton(t);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading'), findsNothing);
  });

  testWidgets('wallet history shows skeleton rows while it loads', (t) async {
    final gate = Completer<void>();
    await signedIn(t, '/wallet', (a) => a.gates['ledger'] = gate);
    await expectSkeleton(t);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading'), findsNothing);
  });

  testWidgets('a number shows a card-shaped skeleton while it loads', (t) async {
    final gate = Completer<void>();
    await signedIn(t, '/order/o1', (a) => a.gates['order'] = gate);
    await expectSkeleton(t);
  });
}
