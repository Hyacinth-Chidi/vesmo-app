import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/ui/screens/country_sheet.dart';

import 'fake_api.dart';
import 'test_app.dart';

Future<MemoryRegionStore> openAccount(WidgetTester tester, {String? saved = 'KE'}) async {
  tester.view.physicalSize = const Size(1236, 2745);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final store = MemoryRegionStore(saved);
  final c = testContainer(FakeVesmoApi(), region: store);
  await pumpApp(tester, c, location: '/account');
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('Profile shows the country for prices', (tester) async {
    await openAccount(tester);
    expect(find.text('Country for prices'), findsOneWidget);
    expect(find.text('Kenya'), findsOneWidget);
  });

  testWidgets('the sheet lists every option and marks the current one', (tester) async {
    await openAccount(tester);
    await tester.tap(find.text('Country for prices'));
    await tester.pumpAndSettle();
    for (final name in ['Nigeria', 'Kenya', 'Ghana', 'South Africa', "Côte d'Ivoire", 'Cameroon', 'Egypt', 'Tanzania',
      'Other countries — US dollars']) {
      expect(find.descendant(of: find.byType(CountrySheet), matching: find.widgetWithText(ListTile, name)), findsOneWidget,
          reason: name);
    }
    expect(find.byKey(const ValueKey('country-selected-KE')), findsOneWidget);
  });

  testWidgets('tapping a country saves it and closes the sheet', (tester) async {
    final store = await openAccount(tester);
    await tester.tap(find.text('Country for prices'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(CountrySheet), matching: find.widgetWithText(ListTile, 'Ghana')));
    await tester.pumpAndSettle();
    expect(store.value, 'GH');
    expect(find.byType(CountrySheet), findsNothing);
    expect(find.text('Ghana'), findsOneWidget);
  });

  testWidgets('a country Vesmo has no currency for reads as other countries', (tester) async {
    await openAccount(tester, saved: 'FR');
    expect(find.text('Other countries — US dollars'), findsOneWidget);
  });
}
