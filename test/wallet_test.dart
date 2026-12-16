import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/providers.dart';
import 'package:vesmo/state/region.dart';
import 'package:vesmo/ui/screens/checkout_sheet.dart';
import 'package:vesmo/ui/art/coin_flow.dart';
import 'package:vesmo/ui/widgets/v_coin.dart';

import 'fake_api.dart';
import 'test_app.dart';

final t0 = DateTime(2026, 12, 10, 12);

List<Pack> twoPacks() => [
      Pack(id: 1, name: 'Starter', credits: 500, badge: '', priceMinor: 300000),
      Pack(id: 2, name: 'Plus', credits: 2000, badge: 'Best value', priceMinor: 1100000),
    ];

Payment pay(String status, {int? granted}) => Payment(
      id: 'p1', reference: 'VSM1', provider: 'korapay', status: status, creditsGranted: granted,
      checkoutUrl: 'https://checkout.korapay.com/VSM1', createdAt: t0,
    );

/// Records where payment pages open: in the app's checkout sheet, or outside.
class Opened {
  final urls = <Uri>[]; // the in-app checkout
  final outside = <Uri>[]; // the phone's browser or another app
  CheckoutEnd end = CheckoutEnd.returned;
  Future<CheckoutEnd> checkout(BuildContext _, Uri u) async {
    urls.add(u);
    return end;
  }

  Future<bool> call(Uri u) async {
    outside.add(u);
    return true;
  }
}

/// The kenyan answer: the same two packs, priced in shillings.
PackList kenyan() => PackList(currency: currencyFor('KES'), packs: [
      Pack(id: 1, name: 'Starter', credits: 500, badge: '', priceMinor: 68000),
      Pack(id: 2, name: 'Plus', credits: 2000, badge: 'Best value', priceMinor: 250000),
    ]);

/// The container behind the last [openWallet], for tests that change the country.
late ProviderContainer walletContainer;

Future<(FakeVesmoApi, Opened)> openWallet(WidgetTester tester,
    {bool verified = true, List<LedgerEntry> ledger = const [], String region = 'NG', void Function(FakeVesmoApi)? setup}) async {
  tester.view.physicalSize = const Size(1236, 2745);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final a = FakeVesmoApi()
    ..signIn(Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: verified, balance: 1240))
    ..packs_ = twoPacks()
    ..ledger_ = ledger
    ..started = pay('pending');
  setup?.call(a);
  final opened = Opened();
  final c = walletContainer = testContainer(a, launcher: opened.call, checkout: opened.checkout, region: MemoryRegionStore(region));
  await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
  await pumpApp(tester, c, location: '/wallet');
  await tester.pump();
  await tester.pump();
  return (a, opened);
}

void resume(WidgetTester tester) {
  for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
      AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

Finder buyButton(String credits) => find.descendant(
      of: find.ancestor(of: find.text(credits), matching: find.byKey(const ValueKey('pack'))),
      matching: find.widgetWithText(FilledButton, 'Buy'),
    );

void main() {
  testWidgets('guestPrompt', (tester) async {
    await pumpApp(tester, testContainer(FakeVesmoApi()), location: '/wallet');
    await tester.pump();
    expect(find.text('Sign in to buy vCredits'), findsOneWidget);
  });

  testWidgets('packsListed', (tester) async {
    await openWallet(tester);
    expect(find.text('1,240'), findsOneWidget);
    expect(find.text('vCredits'), findsWidgets);
    expect(find.byType(VCoin), findsNWidgets(3), reason: 'balance and both packs');
    expect(find.text('500'), findsOneWidget);
    expect(find.text('₦3,000'), findsOneWidget);
    expect(find.text('2,000'), findsOneWidget);
    expect(find.text('₦11,000'), findsOneWidget);
    expect(find.text('Best value'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Buy'), findsNWidgets(2));
  });

  testWidgets('unverifiedMustVerify', (tester) async {
    final (a, opened) = await openWallet(tester, verified: false);
    await tester.tap(buyButton('500'));
    await tester.pumpAndSettle();
    expect(find.text('Verify your email to buy vCredits'), findsOneWidget);
    expect(a.calls.where((c) => c.startsWith('startKorapay')), isEmpty);
    expect(opened.urls, isEmpty);
  });

  testWidgets('buying opens the Korapay checkout inside the app', (tester) async {
    final (a, opened) = await openWallet(tester);
    await tester.tap(buyButton('500'));
    await tester.pumpAndSettle();
    expect(a.calls, contains('startKorapay(1, NGN, 300000)'));
    expect(opened.urls, [Uri.parse('https://checkout.korapay.com/VSM1')]);
    expect(opened.outside, isEmpty, reason: 'no trip to the browser');
  });

  testWidgets('finishing the checkout checks the payment at once', (tester) async {
    final (a, _) = await openWallet(tester);
    a.checkReplies = [pay('succeeded', granted: 500)];
    await tester.tap(buyButton('500'));
    await tester.pumpAndSettle();
    expect(a.calls, contains('checkPayment(p1)'), reason: 'no need to leave and come back');
    expect(find.text('Top-up received'), findsOneWidget);
  });

  testWidgets('resumeChecksPendingPayment', (tester) async {
    final (a, _) = await openWallet(tester);
    a.checkReplies = [pay('succeeded', granted: 500)];
    await tester.tap(buyButton('500'));
    await tester.pumpAndSettle();
    resume(tester);
    await tester.pumpAndSettle();
    expect(a.calls, contains('checkPayment(p1)'));
    expect(find.text('Top-up received'), findsOneWidget);
    expect(find.text('+V 500 is in your wallet.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Top-up received'), findsNothing);
    expect(find.text('Waiting for Korapay to confirm your payment…'), findsNothing);
  });

  testWidgets('stillPendingShowsBanner', (tester) async {
    final (a, _) = await openWallet(tester);
    a.checkReplies = [pay('pending')];
    await tester.tap(buyButton('500'));
    await tester.pumpAndSettle();
    resume(tester);
    await tester.pumpAndSettle();
    expect(find.text('Waiting for Korapay to confirm your payment…'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Check again'), findsOneWidget);
    a.checkReplies = [pay('failed')];
    await tester.tap(find.widgetWithText(OutlinedButton, 'Check again'));
    await tester.pumpAndSettle();
    expect(find.text("Payment didn't go through."), findsOneWidget);
    expect(find.text('Waiting for Korapay to confirm your payment…'), findsNothing);
  });

  testWidgets('prices show in the customer currency', (tester) async {
    final (a, _) = await openWallet(tester, region: 'KE', setup: (a) => a.packsFor['KE'] = kenyan());
    expect(a.calls, contains('packs(KE)'));
    expect(find.text('KSh 680'), findsOneWidget);
    expect(find.text('KSh 2,500'), findsOneWidget);
    expect(find.textContaining('₦'), findsNothing);
  });

  testWidgets('buying sends the currency and amount the customer saw', (tester) async {
    final (a, _) = await openWallet(tester, region: 'KE', setup: (a) => a.packsFor['KE'] = kenyan());
    await tester.tap(buyButton('500'));
    await tester.pumpAndSettle();
    expect(a.calls, contains('startKorapay(1, KES, 68000)'));
  });

  testWidgets('a price change shows a toast and reloads the prices', (tester) async {
    final (a, opened) = await openWallet(tester);
    a.errors['startKorapay'] = [ApiException(409, 'price_changed', 'The price changed. Check it and try again.')];
    a.packs_ = [
      Pack(id: 1, name: 'Starter', credits: 500, badge: '', priceMinor: 320000),
      Pack(id: 2, name: 'Plus', credits: 2000, badge: 'Best value', priceMinor: 1150000),
    ];
    await tester.tap(buyButton('500'));
    await tester.pumpAndSettle();
    expect(find.text('Prices just updated'), findsOneWidget);
    expect(find.text('₦3,200'), findsOneWidget);
    expect(find.text('₦3,000'), findsNothing);
    expect(a.calls.where((c) => c == 'packs(NG)'), hasLength(2));
    expect(opened.urls, isEmpty, reason: 'no checkout at a price the customer never saw');
  });

  testWidgets('no top-ups where no currency is sold', (tester) async {
    await openWallet(tester, region: otherCountries,
        setup: (a) => a.packsFor[otherCountries] = PackList(currency: null, packs: const []));
    expect(find.text("Top-ups aren't available in your country yet."), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Buy'), findsNothing);
  });

  testWidgets('choosing another country reloads the prices', (tester) async {
    final (a, _) = await openWallet(tester, setup: (a) => a.packsFor['KE'] = kenyan());
    expect(find.text('₦3,000'), findsOneWidget);
    await walletContainer.read(regionProvider.notifier).choose('KE');
    await tester.pumpAndSettle();
    expect(a.calls, contains('packs(KE)'));
    expect(find.text('KSh 680'), findsOneWidget);
    expect(find.text('₦3,000'), findsNothing);
  });

  testWidgets('a top-up in history shows what it cost; a purchase shows no money', (tester) async {
    await openWallet(tester, ledger: [
      LedgerEntry(id: 2, kind: 'purchase', amount: -302, createdAt: t0, orderId: 'o1'),
      LedgerEntry(id: 1, kind: 'topup', amount: 1000, createdAt: t0.subtract(const Duration(hours: 2)),
          paidMinor: 68000, paidCurrency: 'KES'),
    ]);
    await tester.scrollUntilVisible(find.text('vCredits bought'), 200);
    final money = find.textContaining(RegExp(r'₦|KSh|\$'));
    expect(find.descendant(of: find.byKey(const ValueKey('entry-1')), matching: find.text('KSh 680')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('entry-2')), matching: money), findsNothing);
  });

  testWidgets('ledgerKindsInWords', (tester) async {
    await openWallet(tester, ledger: [
      LedgerEntry(id: 2, kind: 'purchase', amount: -302, createdAt: t0, orderId: 'o1'),
      LedgerEntry(id: 1, kind: 'topup', amount: 500, createdAt: t0.subtract(const Duration(hours: 2))),
    ]);
    await tester.scrollUntilVisible(find.text('Number bought'), 200);
    expect(find.text('vCredits bought'), findsOneWidget);
    expect(find.text('+V 500'), findsOneWidget);
    expect(find.text('Number bought'), findsOneWidget);
    expect(find.text('-V 302'), findsOneWidget);
  });

  testWidgets('coinFlowIsStillWhenMotionReduced', (tester) async {
    await pumpWith(tester, testContainer(FakeVesmoApi()), const Scaffold(body: Center(child: CoinFlowArt())));
    await tester.pumpAndSettle(); // would time out if the coins kept flying
    expect(find.byType(CoinFlowArt), findsOneWidget);
  });

  testWidgets('coinFlowFliesWithMotionOn', (tester) async {
    await pumpWith(tester, testContainer(FakeVesmoApi()), const Scaffold(body: Center(child: CoinFlowArt())), motion: true);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
