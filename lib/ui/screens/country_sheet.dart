import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/region.dart';
import '../motion/pressable.dart';
import '../motion/sheet.dart';
import '../theme.dart';

/// Opens the "Country for prices" sheet from the Account tab.
Future<void> showCountrySheet(BuildContext context) => showVesmoSheet<void>(context, builder: (_) => const CountrySheet());

/// Lists the countries Vesmo prices in; tapping one saves it and closes.
class CountrySheet extends ConsumerWidget {
  const CountrySheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(regionProvider).value;
    // A country with no currency of its own is shown as "Other countries".
    final selected = supportedCountries.any((c) => c.$1 == current) ? current : otherCountries;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Country for prices', style: ui(20, weight: 600)),
          const SizedBox(height: 6),
          Text('Packs are priced in this country\'s currency where Vesmo can take it, and in US dollars everywhere else.',
              style: ui(13.5, color: VesmoColors.muted, height: 1.45)),
          const SizedBox(height: 10),
          for (final (code, name) in supportedCountries)
            Pressable(scale: .985, highlight: true, child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(name, style: ui(15, weight: code == selected ? 600 : 500)),
              trailing: code == selected
                  ? Icon(Icons.check_rounded, key: ValueKey('country-selected-$code'), color: VesmoColors.text, size: 22)
                  : null,
              onTap: () async {
                final nav = Navigator.of(context);
                await ref.read(regionProvider.notifier).choose(code);
                nav.pop();
              },
            )),
        ]),
      ),
    );
  }
}
