import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/ui/widgets/toast.dart';

import 'fake_api.dart';
import 'test_app.dart';

/// A bare app with buttons that raise toasts.
Future<void> pumpToaster(WidgetTester t, {bool motion = false}) async {
  await t.pumpWidget(MediaQuery(
    data: MediaQueryData(disableAnimations: !motion, padding: const EdgeInsets.only(top: 24)),
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Column(children: [
            TextButton(onPressed: () => showToast(context, 'Code copied', kind: ToastKind.success), child: const Text('ok')),
            TextButton(onPressed: () => showToast(context, "Payment didn't go through.", kind: ToastKind.error), child: const Text('err')),
            TextButton(onPressed: () => showToast(context, 'You were signed out.'), child: const Text('info')),
          ]),
        ),
      ),
    ),
  ));
}

Color? circleColour(WidgetTester t, ToastKind kind) {
  final box = t.widget<Container>(find.byKey(ValueKey('toast-icon-${kind.name}')));
  return (box.decoration as BoxDecoration).color;
}

void main() {
  testWidgets('a toast drops in at the top and leaves by itself', (t) async {
    await pumpToaster(t, motion: true);
    await t.tap(find.text('ok'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Code copied'), findsOneWidget);
    expect(t.getTopLeft(find.byKey(const ValueKey('toast'))).dy, lessThan(120), reason: 'under the status bar, not at the bottom');
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(find.text('Code copied'), findsNothing);
  });

  testWidgets('a success tick is black and white, an error is red, never green', (t) async {
    await pumpToaster(t);
    await t.tap(find.text('ok'));
    await t.pump();
    expect(circleColour(t, ToastKind.success), const Color(0xFFF5F5F5));
    final tick = t.widget<Icon>(find.descendant(of: find.byKey(const ValueKey('toast-icon-success')), matching: find.byType(Icon)));
    expect(tick.color, const Color(0xFF111111));
    await t.tap(find.text('err'));
    await t.pump();
    expect(circleColour(t, ToastKind.error), const Color(0xFF2E1416));
    expect(t.widget<Text>(find.text('!')).style?.color, const Color(0xFFFF6B6F));
  });

  testWidgets('a new toast replaces the one showing', (t) async {
    await pumpToaster(t);
    await t.tap(find.text('ok'));
    await t.pump();
    await t.tap(find.text('info'));
    await t.pump();
    expect(find.text('Code copied'), findsNothing);
    expect(find.text('You were signed out.'), findsOneWidget);
  });

  testWidgets('flicking it up sends it away', (t) async {
    await pumpToaster(t, motion: true);
    await t.tap(find.text('info'));
    await t.pumpAndSettle();
    await t.fling(find.byKey(const ValueKey('toast')), const Offset(0, -80), 800);
    await t.pumpAndSettle();
    expect(find.text('You were signed out.'), findsNothing);
  });

  testWidgets('no connection shows a toast; the screen keeps only Try again', (t) async {
    final api = FakeVesmoApi()
      ..services_ = sampleApps()
      ..errors['services'] = [ApiException.network(), ApiException.network()];
    await pumpApp(t, testContainer(api));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('toast')), findsOneWidget);
    expect(find.text("Can't reach Vesmo. Check your connection and try again."), findsOneWidget, reason: 'once, in the toast');
    expect(find.text('Try again'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('WhatsApp'), findsWidgets);
  });
}
