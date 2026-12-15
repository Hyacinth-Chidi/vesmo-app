import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';
import 'test_app.dart';

/// The Wallet tab's art floats forever, so on it "settle" means waiting long
/// enough for every spring to finish, plus a frame to apply the result.
Future<void> settleOnWallet(WidgetTester t) async {
  await t.pump(const Duration(seconds: 2));
  await t.pump();
}

double highlightOffset(WidgetTester t) =>
    t.getTopLeft(find.byKey(const ValueKey('tab-highlight'))).dx - t.getTopLeft(find.byKey(const ValueKey('tab-bar'))).dx;

FakeVesmoApi withApps() => FakeVesmoApi()..services_ = sampleApps();

Finder tabLabel(String name) => find.descendant(of: find.byKey(const ValueKey('tab-bar')), matching: find.text(name));

void main() {
  testWidgets('theMenuIsWideAndCentred', (t) async {
    await pumpApp(t, testContainer(withApps()));
    await t.pumpAndSettle();
    final bar = t.getRect(find.byKey(const ValueKey('tab-bar')));
    final screen = t.view.physicalSize / t.view.devicePixelRatio;
    expect(bar.width, closeTo((screen.width - 32).clamp(0, 420), .5), reason: '16 px each side, at most 420 wide');
    expect(bar.center.dx, closeTo(screen.width / 2, .5));
  });

  testWidgets('theOpenTabGrowsIntoALabelledCapsule', (t) async {
    await pumpApp(t, testContainer(withApps()));
    await t.pumpAndSettle();
    expect(tabLabel('Services'), findsOneWidget);
    expect(tabLabel('Wallet'), findsNothing, reason: 'closed tabs are icons only');
    final open = t.getSize(find.byKey(const ValueKey('tab-highlight'))).width;
    final iconOnly = t.getSize(find.byTooltip('Orders')).width;
    expect(open, greaterThan(iconOnly * 1.5));
    await t.tap(find.byTooltip('Wallet'));
    await settleOnWallet(t);
    expect(tabLabel('Wallet'), findsOneWidget);
    expect(tabLabel('Services'), findsNothing);
  });

  testWidgets('switching tabs never shakes the tabs in between', (t) async {
    await pumpApp(t, testContainer(withApps()), motion: true);
    await t.pumpAndSettle();
    double ordersIcon() => t.getCenter(find.descendant(of: find.byTooltip('Orders'), matching: find.byType(Icon))).dx;
    var lastOrders = ordersIcon();
    var lastCap = highlightOffset(t);
    await t.tap(find.byTooltip('Wallet'));
    for (var i = 0; i < 45; i++) {
      await t.pump(const Duration(milliseconds: 16));
      final o = ordersIcon(), c = highlightOffset(t);
      expect(o, lessThanOrEqualTo(lastOrders + .01), reason: 'frame $i: Orders slides one way only');
      expect(c, greaterThanOrEqualTo(lastCap - .01), reason: 'frame $i: the capsule never swings back');
      expect(tabLabel('Orders'), findsNothing, reason: 'frame $i: the tab in between never opens');
      lastOrders = o;
      lastCap = c;
    }
    await settleOnWallet(t);
    expect(tabLabel('Wallet'), findsOneWidget);
  });

  testWidgets('tabHighlightSlidesToTappedTab', (t) async {
    await pumpApp(t, testContainer(withApps()), motion: true);
    await t.pumpAndSettle();
    final home = highlightOffset(t);
    await t.tap(find.byTooltip('Wallet'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final mid = highlightOffset(t);
    expect(mid, greaterThan(home), reason: 'moving, not jumping');
    await settleOnWallet(t);
    final end = highlightOffset(t);
    expect(end, greaterThan(mid));
    final wallet = t.getRect(find.byTooltip('Wallet'));
    final bar = t.getRect(find.byKey(const ValueKey('tab-bar')));
    expect(end, closeTo(wallet.left - bar.left, 1), reason: 'it lands on the Wallet tab');
  });

  testWidgets('tabsCrossFade', (t) async {
    await pumpApp(t, testContainer(withApps()), motion: true);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Wallet'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(find.text('Who needs to text you?'), findsOneWidget, reason: 'home is still fading out');
    expect(find.text('Sign in to buy vCredits'), findsOneWidget, reason: 'wallet is fading in');
    await settleOnWallet(t);
    expect(find.text('Who needs to text you?'), findsNothing);
    expect(find.text('Sign in to buy vCredits'), findsOneWidget);
  });

  testWidgets('tabsKeepTheirPlace', (t) async {
    final r = await pumpApp(t, testContainer(withApps()), motion: true);
    await t.pumpAndSettle();
    r.push('/help');
    await t.pumpAndSettle();
    r.pop();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Wallet'));
    await settleOnWallet(t);
    await t.tap(find.byTooltip('Services'));
    await t.pumpAndSettle();
    expect(find.text('Who needs to text you?'), findsOneWidget);
  });
}
