import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/state/connection.dart';
import 'package:vesmo/state/onboarding.dart';
import 'package:vesmo/state/play_billing.dart';
import 'package:vesmo/state/providers.dart';
import 'package:vesmo/state/region.dart';
import 'package:vesmo/state/snapshots.dart';
import 'package:vesmo/ui/app.dart';
import 'package:vesmo/ui/router.dart';
import 'package:vesmo/ui/screens/checkout_sheet.dart';
import 'package:vesmo/ui/theme.dart';

import 'fake_api.dart';
import 'fake_play_billing.dart';

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.value]);
  String? value;
  final writes = <String?>[];
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? v) async {
    value = v;
    writes.add(v);
  }
}

/// Onboarding's "seen it" flag, in memory. Defaults to seen, so tests start in the app.
class MemoryOnboardingStore implements OnboardingStore {
  MemoryOnboardingStore([this.value = true]);
  bool value;
  @override
  Future<bool> seen() async => value;
  @override
  Future<void> markSeen() async => value = true;
}

/// The saved copy of the app's screens, in memory, under Snapshots' own keys.
class MemorySnapshotStore implements SnapshotStore {
  MemorySnapshotStore([Map<String, String>? values]) : values = values ?? {};
  final Map<String, String> values;

  /// The keys written, deletes included, in order.
  final writes = <String>[];
  @override
  Future<Map<String, String>> readAll() async => Map.of(values);
  @override
  Future<void> write(String key, String? value) async {
    writes.add(key);
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

/// The saved "country for prices", in memory.
class MemoryRegionStore implements RegionStore {
  MemoryRegionStore([this.value]);
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String code) async => value = code;
}

ProviderContainer testContainer(FakeVesmoApi api,
        {MemoryTokenStore? store,
        DateTime Function()? clock,
        Future<bool> Function(Uri)? launcher,
        Future<CheckoutEnd> Function(BuildContext, Uri)? checkout,
        Stream<List<ConnectivityResult>>? connectivity,
        OnboardingStore? onboarding,
        RegionStore? region,
        PlayBilling? play,
        SnapshotStore? snapshots}) =>
    ProviderContainer(overrides: [
      apiProvider.overrideWithValue(api),
      tokenStoreProvider.overrideWithValue(store ?? MemoryTokenStore()),
      // The saved copy of the screens: empty unless a test brings one.
      snapshotStoreProvider.overrideWithValue(snapshots ?? MemorySnapshotStore()),
      onboardingStoreProvider.overrideWithValue(onboarding ?? MemoryOnboardingStore()),
      // Prices in naira unless a test picks another country; the phone itself reads nothing.
      regionStoreProvider.overrideWithValue(region ?? MemoryRegionStore('NG')),
      regionReaderProvider.overrideWithValue(() async => const <String, String>{}),
      localeCountryProvider.overrideWithValue(() => null),
      if (clock != null) clockProvider.overrideWithValue(clock),
      launcherProvider.overrideWithValue(launcher ?? (_) async => true),
      checkoutProvider.overrideWithValue(checkout ?? (_, _) async => CheckoutEnd.closed),
      // The phone's network readings; none unless a test sends some.
      connectivityReadingsProvider.overrideWithValue(connectivity ?? const Stream.empty()),
      // Google Play billing: unavailable unless a test brings its own.
      playBillingProvider.overrideWithValue(play ?? FakePlayBilling()),
    ]);

/// Turns on the phone's "Remove animations" for this test, so springs jump,
/// loops stop and screens fade. Tests that check motion pass `motion: true`.
void reduceMotionFor(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// Pumps [child] inside the app theme with the given container.
Future<void> pumpWith(WidgetTester tester, ProviderContainer c, Widget child, {bool motion = false}) async {
  if (!motion) reduceMotionFor(tester);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(theme: vesmoTheme(), scrollBehavior: const VesmoScrollBehavior(), home: child),
  ));
  await tester.pump();
}

/// Pumps the full app (router + shell) at [location].
Future<GoRouter> pumpApp(WidgetTester tester, ProviderContainer c, {String location = '/', bool motion = false}) async {
  if (!motion) reduceMotionFor(tester);
  final router = buildRouter(initialLocation: location);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: VesmoMaterialApp(router: router),
  ));
  await tester.pump();
  return router;
}

/// The location of the top-most screen (pushed routes included).
String currentPath(GoRouter r) {
  final c = r.routerDelegate.currentConfiguration;
  return c.matches.isEmpty ? c.uri.toString() : c.last.matchedLocation;
}
