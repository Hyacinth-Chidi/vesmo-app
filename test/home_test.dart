import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/providers.dart';
import 'package:vesmo/ui/theme.dart';
import 'package:vesmo/ui/widgets/v_coin.dart';
import 'package:vesmo/ui/widgets/vesmo_logo.dart';

import 'fake_api.dart';
import 'test_app.dart';

List<Service> catalogue() => [
      Service(slug: 'whatsapp', name: 'WhatsApp', fromCredits: 99, inStock: true, countryCount: 38, popular: true),
      Service(slug: 'telegram', name: 'Telegram', fromCredits: 114, inStock: true, countryCount: 21, popular: true),
      Service(slug: 'oldapp', name: 'OldApp', fromCredits: null, inStock: false, countryCount: 0, popular: false),
    ];

void main() {
  testWidgets('guestSeesServicesAndSignIn', (tester) async {
    final api = FakeVesmoApi()..services_ = catalogue();
    await pumpApp(tester, testContainer(api));
    await tester.pumpAndSettle();
    expect(find.text('Who needs to text you?'), findsOneWidget);
    expect(find.text('WhatsApp'), findsWidgets);
    expect(find.text('38 countries'), findsWidgets);
    expect(find.text('99'), findsWidgets);
    expect(find.byType(VCoin), findsWidgets, reason: 'prices carry the V coin');
    expect(find.text('credits'), findsNothing);
    expect(find.text('Out of stock'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Sign in'), findsNothing, reason: 'the person ring replaced the pill');
    expect(find.byKey(const ValueKey('sign-in-ring')), findsOneWidget);
    expect(find.bySemanticsLabel('Sign in'), findsOneWidget);
    expect(find.byType(VesmoLogo), findsOneWidget);
    expect(find.bySemanticsLabel('Vesmo'), findsOneWidget);
  });

  testWidgets('signedInShowsBalanceAndWaitingNumber', (tester) async {
    final api = FakeVesmoApi()
      ..services_ = catalogue()
      ..signIn(Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: true, balance: 1240))
      ..orders_ = [testOrder(service: 'whatsapp')];
    final c = testContainer(api);
    await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
    await pumpApp(tester, c);
    await tester.pumpAndSettle();
    expect(find.text('1,240'), findsOneWidget);
    expect(find.text('Your vCredits'), findsOneWidget);
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('1 waiting for a code'), findsOneWidget);
  });

  // The greeting reads the app's clock, like the rest of the app, so it's the
  // same on every run of a test or a store screenshot.
  for (final (hour, greeting) in [(9, 'Good morning,'), (14, 'Good afternoon,'), (19, 'Good evening,')]) {
    testWidgets('the greeting follows the app clock at $hour:03', (tester) async {
      final api = FakeVesmoApi()
        ..services_ = catalogue()
        ..signIn(Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: true, balance: 1240));
      final c = testContainer(api, clock: () => DateTime(2026, 12, 10, hour, 3));
      await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
      await pumpApp(tester, c);
      await tester.pumpAndSettle();
      expect(find.text(greeting), findsOneWidget);
    });
  }

  testWidgets('searchFiltersViaApi', (tester) async {
    final api = FakeVesmoApi()..services_ = catalogue();
    await pumpApp(tester, testContainer(api));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tele');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(api.calls, contains('services(q: tele, popular: false)'));
    expect(find.text('WhatsApp'), findsNothing);
    expect(find.text('Telegram'), findsOneWidget);
  });

  testWidgets('tapOpensService', (tester) async {
    final api = FakeVesmoApi()..services_ = catalogue();
    final router = await pumpApp(tester, testContainer(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WhatsApp').first);
    await tester.pumpAndSettle();
    expect(currentPath(router), '/service/whatsapp');
  });

  testWidgets('errorThenRetry', (tester) async {
    final api = FakeVesmoApi()
      ..services_ = catalogue()
      ..errors['services'] = [ApiException.network(), ApiException.network()];
    await pumpApp(tester, testContainer(api));
    await tester.pumpAndSettle();
    expect(find.text("Can't reach Vesmo. Check your connection and try again."), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp'), findsWidgets);
  });

  testWidgets('the person ring opens sign-in as a sheet over home', (tester) async {
    final api = FakeVesmoApi()..services_ = catalogue();
    final router = await pumpApp(tester, testContainer(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sign-in-ring')));
    await tester.pumpAndSettle();
    expect(currentPath(router), '/sign-in');
    expect(find.text('Who needs to text you?'), findsOneWidget, reason: 'home stays behind the sheet');
    expect(find.byType(AppBar), findsNothing);
  });

  group('support button', () {
    Future<GoRouter> signedInHome(WidgetTester tester, {int unread = 0}) async {
      final me = Me(id: 'u1', email: 'a@x.com', name: 'Ada', emailVerified: true, balance: 1240, supportUnread: unread);
      final api = FakeVesmoApi()
        ..services_ = catalogue()
        ..signIn(me);
      final c = testContainer(api);
      await c.read(sessionProvider.notifier).signIn('a@x.com', 'x');
      final router = await pumpApp(tester, c);
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('signed in, it fills the right of the header and the greeting stays left', (tester) async {
      await signedInHome(tester);
      final button = find.byKey(const ValueKey('home-support'));
      expect(button, findsOneWidget);
      expect(find.bySemanticsLabel('Help and support'), findsOneWidget);
      final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(tester.getRect(button).right, greaterThan(width - 30), reason: 'sits at the right edge, inside the page margin');
      expect(tester.getRect(find.text('Ada')).left, lessThan(width / 2), reason: 'the avatar and greeting stay on the left');
      expect(find.byKey(const ValueKey('sign-in-ring')), findsNothing);
    });

    testWidgets('it opens Help', (tester) async {
      final router = await signedInHome(tester);
      await tester.tap(find.byKey(const ValueKey('home-support')));
      await tester.pumpAndSettle();
      expect(currentPath(router), '/help');
    });

    testWidgets('a red dot shows only while a support reply is unread', (tester) async {
      await signedInHome(tester, unread: 1);
      final dot = find.byKey(const ValueKey('home-support-dot'));
      expect(dot, findsOneWidget);
      final colour = (tester.widget<Container>(dot).decoration! as BoxDecoration).color;
      expect(colour, VesmoColors.danger, reason: 'the owner asked for no green');
      expect(find.bySemanticsLabel('Help and support, new reply'), findsOneWidget);
    });

    testWidgets('no dot when everything is read', (tester) async {
      await signedInHome(tester);
      expect(find.byKey(const ValueKey('home-support-dot')), findsNothing);
    });

    testWidgets('signed out, the corner keeps the sign-in ring and no support button', (tester) async {
      await pumpApp(tester, testContainer(FakeVesmoApi()..services_ = catalogue()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-support')), findsNothing);
      expect(find.byKey(const ValueKey('sign-in-ring')), findsOneWidget);
    });
  });

  testWidgets('an empty catalogue says so instead of a blank screen', (tester) async {
    final api = FakeVesmoApi()..services_ = [];
    await pumpApp(tester, testContainer(api));
    await tester.pumpAndSettle();
    expect(find.text('No apps to show yet'), findsOneWidget);
    expect(find.text('Numbers are on their way. Pull down to check again.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('bottom menu switches tabs', (tester) async {
    final api = FakeVesmoApi()..services_ = catalogue();
    final router = await pumpApp(tester, testContainer(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Wallet'));
    await tester.pumpAndSettle();
    expect(currentPath(router), '/wallet');
  });
}
