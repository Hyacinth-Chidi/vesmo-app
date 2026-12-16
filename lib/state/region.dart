import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Any country Vesmo has no currency for: customers there pay in US dollars.
const otherCountries = 'OTHER';

/// The countries whose currency Korapay can collect, in the order the
/// "Country for prices" sheet lists them, then everywhere else.
const supportedCountries = <(String, String)>[
  ('NG', 'Nigeria'),
  ('KE', 'Kenya'),
  ('GH', 'Ghana'),
  ('ZA', 'South Africa'),
  ('CI', "Côte d'Ivoire"),
  ('CM', 'Cameroon'),
  ('EG', 'Egypt'),
  ('TZ', 'Tanzania'),
  (otherCountries, 'Other countries — US dollars'),
];

/// "KE" → "Kenya"; any country not listed reads as other countries.
String countryName(String code) =>
    supportedCountries.firstWhere((c) => c.$1 == code, orElse: () => supportedCountries.last).$2;

/// Remembers, on this phone, the country the customer picked for prices.
abstract class RegionStore {
  Future<String?> read();
  Future<void> write(String code);
}

class SecureRegionStore implements RegionStore {
  static const _key = 'vesmo.region';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String code) => _storage.write(key: _key, value: code);
}

final regionStoreProvider = Provider<RegionStore>((ref) => SecureRegionStore());

const _channel = MethodChannel('vesmo/region');

/// The SIM's and the mobile network's countries, lower case and possibly
/// empty, read from Android's TelephonyManager.
final regionReaderProvider = Provider<Future<Map<String, String>> Function()>(
  (ref) => () async => await _channel.invokeMapMethod<String, String>('countries') ?? const {},
);

/// The country in the phone's language and region setting, if any.
final localeCountryProvider = Provider<String? Function()>((ref) => () => PlatformDispatcher.instance.locale.countryCode);

final _code = RegExp(r'^[A-Z]{2}$');

/// The country prices are shown for: the customer's choice, else the SIM's
/// country, the network's, the phone's region setting, or other countries.
class RegionController extends AsyncNotifier<String> {
  @override
  Future<String> build() async {
    final saved = (await ref.read(regionStoreProvider).read())?.trim().toUpperCase() ?? '';
    if (saved == otherCountries || _code.hasMatch(saved)) return saved;
    var phone = const <String, String>{};
    try {
      phone = await ref.read(regionReaderProvider)();
    } catch (_) {
      // No telephony (a tablet, an emulator): fall through to the region setting.
    }
    for (final v in [phone['sim'], phone['network'], ref.read(localeCountryProvider)()]) {
      final c = v?.trim().toUpperCase() ?? '';
      if (_code.hasMatch(c)) return c;
    }
    return otherCountries;
  }

  /// Saves the customer's choice, so it wins over the SIM from now on.
  Future<void> choose(String code) async {
    final c = code.trim().toUpperCase();
    await ref.read(regionStoreProvider).write(c);
    state = AsyncData(c);
  }
}

final regionProvider = AsyncNotifierProvider<RegionController, String>(RegionController.new);
