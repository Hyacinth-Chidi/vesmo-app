import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vesmo/state/region.dart';

import 'test_app.dart';

ProviderContainer regionContainer(
    {String? saved, Map<String, String> phone = const {}, String? locale, MemoryRegionStore? store, bool unreadable = false}) {
  final c = ProviderContainer(overrides: [
    regionStoreProvider.overrideWithValue(store ?? MemoryRegionStore(saved)),
    regionReaderProvider.overrideWithValue(() async {
      if (unreadable) throw PlatformException(code: 'unavailable');
      return phone;
    }),
    localeCountryProvider.overrideWithValue(() => locale),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('a saved choice comes first', () async {
    final c = regionContainer(saved: 'KE', phone: {'sim': 'ng', 'network': 'ng'}, locale: 'US');
    expect(await c.read(regionProvider.future), 'KE');
  });

  test('then the SIM', () async {
    final c = regionContainer(phone: {'sim': 'gh', 'network': 'ng'}, locale: 'US');
    expect(await c.read(regionProvider.future), 'GH');
  });

  test('then the mobile network', () async {
    final c = regionContainer(phone: {'sim': '', 'network': 'za'}, locale: 'US');
    expect(await c.read(regionProvider.future), 'ZA');
  });

  test("then the phone's region setting", () async {
    final c = regionContainer(phone: {'sim': '', 'network': ''}, locale: 'FR');
    expect(await c.read(regionProvider.future), 'FR');
  });

  test('otherwise other countries', () async {
    final c = regionContainer();
    expect(await c.read(regionProvider.future), otherCountries);
  });

  test('a phone that cannot be read falls back to its region setting', () async {
    final c = regionContainer(unreadable: true, locale: 'ke');
    expect(await c.read(regionProvider.future), 'KE');
  });

  test('ignores readings that are not country codes', () async {
    final c = regionContainer(phone: {'sim': '310', 'network': ' '}, locale: 'NG');
    expect(await c.read(regionProvider.future), 'NG');
  });

  test('choose saves the country', () async {
    final store = MemoryRegionStore();
    final c = regionContainer(store: store, phone: {'sim': 'ng'});
    expect(await c.read(regionProvider.future), 'NG');
    await c.read(regionProvider.notifier).choose('ke');
    expect(c.read(regionProvider).value, 'KE');
    expect(store.value, 'KE');
  });

  test('the countries to choose from, and their names', () {
    expect(supportedCountries.map((c) => c.$2).toList(), [
      'Nigeria', 'Kenya', 'Ghana', 'South Africa', "Côte d'Ivoire", 'Cameroon', 'Egypt', 'Tanzania',
      'Other countries — US dollars',
    ]);
    expect(countryName('KE'), 'Kenya');
    expect(countryName('FR'), 'Other countries — US dollars');
    expect(countryName(otherCountries), 'Other countries — US dollars');
  });
}
