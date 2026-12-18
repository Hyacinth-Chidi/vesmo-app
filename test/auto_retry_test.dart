import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/ui/widgets/error_view.dart';

import 'fake_api.dart';
import 'test_app.dart';

const wifi = [ConnectivityResult.wifi];
const mobile = [ConnectivityResult.mobile];
const none = [ConnectivityResult.none];

int loads(FakeVesmoApi api) => api.calls.where((c) => c.startsWith('services')).length;

/// Home fails to load [failures] times in a row (it asks for two lists per
/// load), so it lands on "Try again". Returns the fake network readings.
Future<StreamController<List<ConnectivityResult>>> failingHome(WidgetTester t, FakeVesmoApi api, {required List<Object> failures}) async {
  final net = StreamController<List<ConnectivityResult>>.broadcast();
  addTearDown(net.close);
  api
    ..services_ = sampleApps()
    ..errors['services'] = failures;
  await pumpApp(t, testContainer(api, connectivity: net.stream));
  await t.pumpAndSettle();
  expect(find.text('Try again'), findsOneWidget);
  return net;
}

Future<void> send(WidgetTester t, StreamController<List<ConnectivityResult>> net, List<ConnectivityResult> r) async {
  net.add(r);
  await t.pump();
}

/// Lets the "no connection" toast leave, without reaching the 10 s retry.
Future<void> letToastGo(WidgetTester t) async {
  await t.pump(const Duration(seconds: 5));
  await t.pump(const Duration(milliseconds: 600));
  expect(find.byKey(const ValueKey('toast')), findsNothing);
}

void main() {
  // A fresh pair each time, as the real app makes a new error per failure.
  List<Object> offline() => [ApiException.network(), ApiException.network()];

  testWidgets('the screen reloads by itself when the connection comes back', (t) async {
    final api = FakeVesmoApi();
    final net = await failingHome(t, api, failures: offline());
    await send(t, net, none);
    await send(t, net, wifi);
    await t.pumpAndSettle();
    expect(find.text('WhatsApp'), findsWidgets);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('switching from mobile data to Wi-Fi reloads too', (t) async {
    final api = FakeVesmoApi();
    final net = await failingHome(t, api, failures: offline());
    await send(t, net, mobile);
    await send(t, net, wifi);
    await t.pumpAndSettle();
    expect(find.text('WhatsApp'), findsWidgets);
  });

  testWidgets('losing the connection does not reload', (t) async {
    final api = FakeVesmoApi();
    final net = await failingHome(t, api, failures: offline());
    final before = loads(api);
    await send(t, net, wifi);
    await send(t, net, none);
    await t.pump(const Duration(seconds: 1));
    expect(loads(api), before);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('with no word from the phone it still retries after 10 seconds', (t) async {
    final api = FakeVesmoApi();
    await failingHome(t, api, failures: offline());
    final before = loads(api);
    await t.pump(const Duration(seconds: 9));
    expect(loads(api), before, reason: 'not yet');
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.text('WhatsApp'), findsWidgets);
  });

  testWidgets('an automatic retry that fails again stays quiet', (t) async {
    final api = FakeVesmoApi();
    final net = await failingHome(t, api, failures: [...offline(), ...offline()]);
    expect(find.byKey(const ValueKey('toast')), findsOneWidget, reason: 'the first failure is shown');
    await letToastGo(t);
    final before = loads(api);
    await send(t, net, none);
    await send(t, net, wifi);
    await t.pumpAndSettle();
    expect(loads(api), greaterThan(before), reason: 'it did retry');
    expect(find.text('Try again'), findsOneWidget);
    expect(find.byKey(const ValueKey('toast')), findsNothing);
  });

  testWidgets('tapping Try again still shows the toast when it fails', (t) async {
    final api = FakeVesmoApi();
    await failingHome(t, api, failures: [...offline(), ...offline()]);
    await letToastGo(t);
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('toast')), findsOneWidget);
  });

  testWidgets('other errors wait for Try again', (t) async {
    final api = FakeVesmoApi();
    final broken = [ApiException(500, 'server', 'Something went wrong.'), ApiException(500, 'server', 'Something went wrong.')];
    final net = await failingHome(t, api, failures: broken);
    final before = loads(api);
    await send(t, net, none);
    await send(t, net, wifi);
    await t.pump(const Duration(seconds: 15));
    expect(loads(api), before);
    expect(find.text('Something went wrong.'), findsOneWidget);
  });

  group('a screen showing its saved copy', () {
    Future<StreamController<List<ConnectivityResult>>> open(WidgetTester t, List<Object> failures) async {
      final net = StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(net.close);
      await pumpWith(t, testContainer(FakeVesmoApi(), connectivity: net.stream), _SavedCopyScreen(failures: failures));
      await t.pump();
      return net;
    }

    testWidgets('offline: one toast, and a reload when the connection comes back', (t) async {
      final net = await open(t, [ApiException.network()]);
      expect(find.byKey(const ValueKey('toast')), findsOneWidget);
      expect(find.text('Saved copy'), findsOneWidget);
      expect(find.text('Try again'), findsNothing, reason: 'the saved copy stays on screen');
      await send(t, net, none);
      await send(t, net, wifi);
      await t.pump(const Duration(milliseconds: 10));
      expect(find.text('reloads: 1'), findsOneWidget);
      expect(find.text('fresh'), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('offline: a reload after 10 seconds with no word from the phone', (t) async {
      await open(t, [ApiException.network()]);
      await t.pump(const Duration(seconds: 9));
      expect(find.text('reloads: 0'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(find.text('reloads: 1'), findsOneWidget);
      expect(find.text('fresh'), findsOneWidget);
    });

    testWidgets('offline: an automatic retry that fails again stays quiet', (t) async {
      final net = await open(t, [ApiException.network(), ApiException.network()]);
      expect(find.byKey(const ValueKey('toast')), findsOneWidget);
      await letToastGo(t);
      await send(t, net, none);
      await send(t, net, wifi);
      await t.pump(const Duration(milliseconds: 10));
      await t.pump();
      expect(find.text('reloads: 1'), findsOneWidget);
      expect(find.text('stale'), findsOneWidget, reason: 'the retry failed again');
      expect(find.byKey(const ValueKey('toast')), findsNothing);
    });

    testWidgets('another error: nothing happens', (t) async {
      final net = await open(t, [ApiException(500, 'server', 'Something went wrong.')]);
      expect(find.byKey(const ValueKey('toast')), findsNothing);
      await send(t, net, none);
      await send(t, net, wifi);
      await t.pump(const Duration(seconds: 15));
      expect(find.text('reloads: 0'), findsOneWidget);
    });
  });
}

/// A screen with a saved copy on show that fails to refresh [failures] times,
/// as the real screens do: the error clears when a reload starts and comes
/// back if it fails.
class _SavedCopyScreen extends StatefulWidget {
  const _SavedCopyScreen({required this.failures});
  final List<Object> failures;
  @override
  State<_SavedCopyScreen> createState() => _SavedCopyScreenState();
}

class _SavedCopyScreenState extends State<_SavedCopyScreen> {
  int reloads = 0;
  Object? error;

  Object? _next() => widget.failures.isEmpty ? null : widget.failures.removeAt(0);

  @override
  void initState() {
    super.initState();
    error = _next();
  }

  Future<void> _reload() async {
    setState(() {
      reloads++;
      error = null;
    });
    await Future<void>.delayed(Duration.zero);
    if (mounted) setState(() => error = _next());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          const Text('Saved copy'),
          Text('reloads: $reloads'),
          Text(error == null ? 'fresh' : 'stale'),
          if (error != null) OfflineRetry(error: error!, onRetry: _reload),
        ]),
      );
}
