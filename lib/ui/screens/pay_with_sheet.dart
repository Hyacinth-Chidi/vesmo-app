import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../format.dart';
import '../motion/pressable.dart';
import '../motion/sheet.dart';
import '../theme.dart';

/// How the customer pays for a pack in the app.
enum PayMethod { googlePlay, korapay }

/// Asks how to pay for a pack of [credits]: Google Play first, then Korapay.
/// Null when the sheet is closed without a choice.
Future<PayMethod?> showPayWithSheet(BuildContext context,
        {required int credits, required String playPrice, required String korapayPrice}) =>
    showVesmoSheet<PayMethod>(context,
        builder: (_) => PayWithSheet(credits: credits, playPrice: playPrice, korapayPrice: korapayPrice));

class PayWithSheet extends StatelessWidget {
  const PayWithSheet({super.key, required this.credits, required this.playPrice, required this.korapayPrice});
  final int credits;
  final String playPrice, korapayPrice;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(formatCredits(credits), style: ui(20, weight: 600)),
          const SizedBox(height: 4),
          Text('Pay with', style: ui(13.5, color: VesmoColors.muted)),
          const SizedBox(height: 10),
          _Method(
            key: const ValueKey('pay-google-play'),
            mark: SvgPicture.asset(
              'assets/brands/googleplay.svg',
              width: 18,
              height: 18,
              colorFilter: const ColorFilter.mode(VesmoColors.simInk, BlendMode.srcIn),
            ),
            name: 'Google Play',
            detail: 'Saved cards and Google Play balance',
            price: playPrice,
            onTap: () => Navigator.of(context).pop(PayMethod.googlePlay),
          ),
          _Method(
            key: const ValueKey('pay-korapay'),
            mark: Text('K', style: numberStyle(17, color: VesmoColors.simInk, weight: 800, letterSpacing: 0).copyWith(height: 1)),
            name: 'Korapay',
            detail: 'Card, bank transfer or mobile money',
            price: korapayPrice,
            onTap: () => Navigator.of(context).pop(PayMethod.korapay),
          ),
        ]),
      );
}

/// One way to pay: its mark on a brushed-silver disc (the V coin's finish),
/// its name and what it takes, and the price it charges.
class _Method extends StatelessWidget {
  const _Method({super.key, required this.mark, required this.name, required this.detail, required this.price, required this.onTap});
  final Widget mark;
  final String name, detail, price;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        scale: .985,
        highlight: true,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          leading: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: VesmoColors.simSilver,
                stops: [0, .38, .66, 1],
              ),
              border: Border.all(color: const Color(0xFF9A9A9A)),
            ),
            child: mark,
          ),
          title: Text(name, style: ui(15, weight: 600)),
          subtitle: Text(detail, style: ui(12.5, color: VesmoColors.muted)),
          trailing: Text(price, style: ui(14.5, weight: 600)),
          onTap: onTap,
        ),
      );
}
