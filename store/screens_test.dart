// Draws the app screens used in the Play Store screenshots, from the real app
// code with made-up demo data. It isn't part of the normal test run (that
// only covers test/). Run it through store/export.sh, or on its own:
//
//   flutter test store/screens_test.dart --update-goldens
//
// which writes store/screens/<name>.png at 1080 px wide.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/api/vesmo_api.dart';
import 'package:vesmo/state/providers.dart';
import 'package:vesmo/ui/app.dart';

import '../test/fake_api.dart';
import '../test/test_app.dart';

/// The screens, by the name frames.html uses, and where each opens.
const _screens = {
  'number': '/order/o1',
  'home': '/',
  'countries': '/service/whatsapp',
  'numbers': '/orders',
  'wallet': '/wallet',
  'support': '/help/t1',
};

/// A fixed evening, so the greeting and times are the same on every run.
final _now = DateTime(2026, 12, 10, 19, 3);

/// Loads every font the app declares, so text and icons draw as on a phone
/// (tests otherwise draw each letter as a box).
Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

// Phone numbers come from ranges set aside for fiction: +1 xxx 555 01xx and
// +44 7700 900xxx. Nobody owns them.
Order _order(String id, String status, String service, String country, String iso, String phone, int credits,
        {required Duration ago, Duration? expiresIn, List<Sms> sms = const []}) =>
    Order(
      id: id, service: service, country: country, countryIso: iso, credits: credits, status: status, phone: phone,
      expiresAt: expiresIn == null ? null : _now.add(expiresIn), createdAt: _now.subtract(ago), needsReview: false,
      canCancel: status == 'ACTIVE' && sms.isEmpty, sms: sms,
    );

FakeVesmoApi _demo() => FakeVesmoApi()
  ..services_ = [
    Service(slug: 'whatsapp', name: 'WhatsApp', fromCredits: 99, inStock: true, countryCount: 38, popular: true),
    Service(slug: 'tiktok', name: 'TikTok', fromCredits: 72, inStock: true, countryCount: 33, popular: true),
    Service(slug: 'telegram', name: 'Telegram', fromCredits: 114, inStock: true, countryCount: 41, popular: true),
    Service(slug: 'instagram', name: 'Instagram', fromCredits: 64, inStock: true, countryCount: 29, popular: true),
    Service(slug: 'google', name: 'Google', fromCredits: 86, inStock: true, countryCount: 52, popular: true),
  ]
  ..countriesBySlug = {
    'whatsapp': [
      Country(slug: 'england', name: 'United Kingdom', iso: 'GB', prefix: '+44', credits: 302, successRate: 96, inStock: true),
      Country(slug: 'usa', name: 'United States', iso: 'US', prefix: '+1', credits: 214, successRate: 93, inStock: true),
      Country(slug: 'germany', name: 'Germany', iso: 'DE', prefix: '+49', credits: 268, successRate: 91, inStock: true),
      Country(slug: 'canada', name: 'Canada', iso: 'CA', prefix: '+1', credits: 156, successRate: 90, inStock: true),
      Country(slug: 'netherlands', name: 'Netherlands', iso: 'NL', prefix: '+31', credits: 241, successRate: 88, inStock: true),
      Country(slug: 'france', name: 'France', iso: 'FR', prefix: '+33', credits: 233, successRate: 87, inStock: true),
      Country(slug: 'brazil', name: 'Brazil', iso: 'BR', prefix: '+55', credits: 99, successRate: 85, inStock: true),
    ],
  }
  ..orders_ = [
    _order('o1', 'COMPLETED', 'tiktok', 'usa', 'us', '+12025550143', 158, ago: const Duration(minutes: 2), sms: [
      Sms(sender: 'TikTok', text: '[TikTok] 482913 is your verification code.', code: '482913',
          receivedAt: _now.subtract(const Duration(minutes: 1))),
    ]),
    _order('o2', 'ACTIVE', 'telegram', 'england', 'gb', '+447700900461', 114,
        ago: const Duration(minutes: 1), expiresIn: const Duration(minutes: 17, seconds: 5)),
    _order('o4', 'COMPLETED', 'whatsapp', 'england', 'gb', '+447700900218', 302, ago: const Duration(hours: 1), sms: [
      Sms(sender: 'WhatsApp', text: 'Your WhatsApp code: 731-044', code: '731044',
          receivedAt: _now.subtract(const Duration(minutes: 58))),
    ]),
    _order('o3', 'REFUNDED', 'google', 'canada', 'ca', '+14165550172', 156, ago: const Duration(hours: 3)),
  ]
  // The logo tiles the live server sends the app, saved in store/logos/.
  ..logos_ = {
    for (final slug in ['tiktok', 'whatsapp', 'telegram', 'instagram', 'google'])
      slug: Logo(File('store/logos/$slug.svg').readAsBytesSync(), isSvg: true),
  }
  ..supportThreads_ = [
    SupportThread(
      id: 't1', topic: 'number', status: 'answered', unread: false,
      order: SupportOrderRef(id: 'o2', service: 'telegram', country: 'england', status: 'ACTIVE'),
      messages: [
        SupportMessage(id: 1, author: 'customer', body: "Hi, my Telegram number hasn't received a code yet. Can you check it?",
            at: _now.subtract(const Duration(minutes: 6))),
        SupportMessage(id: 2, author: 'support',
            body: "Hi Ada, we've checked your number and it's working. If no code arrives before the timer ends, "
                'your 114 vCredits come back to your balance.',
            at: _now.subtract(const Duration(minutes: 4))),
        SupportMessage(id: 3, author: 'customer', body: 'Great, thank you!', at: _now.subtract(const Duration(minutes: 3))),
      ],
      createdAt: _now.subtract(const Duration(minutes: 6)), updatedAt: _now.subtract(const Duration(minutes: 3)),
    ),
  ]
  ..packCurrency = currencyFor('USD')
  ..packs_ = [
    Pack(id: 1, name: 'Starter', credits: 300, badge: '', priceMinor: 199),
    Pack(id: 2, name: 'Regular', credits: 900, badge: 'Popular', priceMinor: 499),
    Pack(id: 3, name: 'Pro', credits: 2000, badge: '', priceMinor: 999),
    Pack(id: 4, name: 'Max', credits: 4500, badge: 'Best value', priceMinor: 1999),
  ]
  ..signIn(Me(id: 'u1', email: 'ada@example.com', name: 'Ada', emailVerified: true, balance: 1240));

void main() {
  setUpAll(_loadFonts);

  for (final MapEntry(key: name, value: location) in _screens.entries) {
    testWidgets('store screen $name', (tester) async {
      // A 1080 x 2340 phone. The support chat sits at the bottom of its
      // screen, so it gets a shorter screen that fits the part of the phone
      // a store frame shows.
      tester.view.physicalSize = Size(1080, name == 'support' ? 1840 : 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      final c = testContainer(_demo(), clock: () => _now, region: MemoryRegionStore('US'));
      await c.read(sessionProvider.notifier).signIn('ada@example.com', 'x');
      await pumpApp(tester, c, location: location);
      // Give the logo pictures time to decode and the entrance animations
      // time to finish.
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
        await tester.pump(const Duration(milliseconds: 500));
      }
      await expectLater(find.byType(VesmoMaterialApp), matchesGoldenFile('screens/$name.png'));
      await tester.pumpWidget(const SizedBox());
    });
  }
}
