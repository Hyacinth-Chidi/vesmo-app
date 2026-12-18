import 'package:flutter_test/flutter_test.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/play_billing.dart';
import 'package:vesmo/state/providers.dart';

import 'fake_api.dart';
import 'fake_play_billing.dart';
import 'test_app.dart';

final ada = Me(id: 'u1', email: 'ada@example.com', name: 'Ada', emailVerified: true, balance: 1240);

PlayUpdate update(PlayStatus status) => PlayUpdate(productId: 'pack_330', token: 'tok1', status: status);

/// Ada on the Services tab, with Google Play listening.
Future<(FakeVesmoApi, FakePlayBilling)> openServices(WidgetTester tester) async {
  final api = FakeVesmoApi()
    ..signIn(ada)
    ..services_ = sampleApps();
  final play = FakePlayBilling(isAvailable: true);
  final c = testContainer(api, play: play);
  await c.read(sessionProvider.notifier).signIn(ada.email, 'x');
  await pumpApp(tester, c);
  await tester.pumpAndSettle();
  return (api, play);
}

void main() {
  testWidgets('a credited Google Play purchase shows Top-up received on any screen', (tester) async {
    final (api, play) = await openServices(tester);
    api.playResult = PlayResult(
      payment: Payment(id: 'p1', reference: 'VSM1', provider: 'play', status: 'succeeded', creditsGranted: 330,
          createdAt: DateTime(2026, 12, 18, 12)),
      balance: 1570,
    );
    play.emit([update(PlayStatus.purchased)]);
    await tester.pumpAndSettle();
    expect(find.text('Top-up received'), findsOneWidget);
    expect(find.text('+V 330 is in your wallet.'), findsOneWidget);
  });

  testWidgets('a pending Google Play payment says so', (tester) async {
    final (_, play) = await openServices(tester);
    play.emit([update(PlayStatus.pending)]);
    await tester.pumpAndSettle();
    expect(find.text('Payment pending. Your vCredits arrive when Google confirms it.'), findsOneWidget);
  });

  testWidgets("another account's purchase says which account to use", (tester) async {
    final (api, play) = await openServices(tester);
    api.playError = ApiException(403, 'purchase_mismatch', 'This purchase belongs to another account.');
    play.emit([update(PlayStatus.purchased)]);
    await tester.pumpAndSettle();
    expect(find.text('This purchase belongs to another Vesmo account. Sign in to that account to receive it.'), findsOneWidget);
  });

  testWidgets('a Google Play failure shows its message', (tester) async {
    final (_, play) = await openServices(tester);
    play.emit([update(PlayStatus.error)]);
    await tester.pumpAndSettle();
    expect(find.text("Google Play couldn't finish the payment. Please try again."), findsOneWidget);
  });
}
