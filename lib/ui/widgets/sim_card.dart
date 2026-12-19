import 'package:material_ui/material_ui.dart';

import '../motion/pressable.dart';
import '../../format.dart';
import '../../names.dart';
import '../theme.dart';
import 'flag.dart';
import 'service_avatar.dart';

/// The number as a brushed-silver SIM card (direction A in the owner's dark style).
class SimCard extends StatelessWidget {
  const SimCard({
    super.key,
    required this.phone,
    required this.subtitle,
    required this.left,
    required this.serviceSlug,
    required this.serviceName,
    this.countryIso = '',
    this.onCopy,
    this.bump,
  });
  final String phone;
  final String subtitle;
  final Duration? left;

  /// The app the number is for: its slug (for the logo) and display name.
  final String serviceSlug, serviceName;

  /// The country's two-letter code, any case. '' or a code without a flag
  /// shows the logo alone.
  final String countryIso;
  final VoidCallback? onCopy;

  /// Scales the card by 1 + 0.08 × value: a spring kick makes it bump.
  final Animation<double>? bump;

  @override
  Widget build(BuildContext context) {
    final b = bump;
    final card = _card();
    if (b == null) return card;
    return AnimatedBuilder(
      animation: b,
      child: card,
      builder: (context, child) => Transform.scale(scale: 1 + .08 * b.value, child: child),
    );
  }

  Widget _card() {
    return AspectRatio(
      aspectRatio: 1.62,
      child: ClipPath(
        clipper: _SimClip(),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: VesmoColors.simSilver,
              stops: [0, .38, .66, 1],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: Text(
                  'vesmo',
                  style: ui(14, weight: 700, color: VesmoColors.simInk),
                ),
              ),
              Positioned(left: 0, top: 44, child: _Chip(key: const ValueKey('sim-chip'))),
              Positioned(
                right: 7,
                top: 40,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (left != null) ...[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Time left',
                            style: ui(11, color: const Color(0xFF4A4A4A)),
                          ),
                          Text(
                            formatCountdown(left!),
                            style: numberStyle(21, color: VesmoColors.simInk),
                          ),
                        ],
                      ),
                      const SizedBox(width: 14),
                    ],
                    _AppBadge(slug: serviceSlug, name: serviceName, iso: countryIso),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 22,
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatPhone(phone),
                          style: numberStyle(22, color: VesmoColors.simInk),
                        ),
                      ),
                    ),
                    if (onCopy != null)
                      Pressable(scale: .85, child: IconButton(
                        tooltip: 'Copy number',
                        onPressed: onCopy,
                        icon: const Icon(
                          Icons.copy_rounded,
                          size: 19,
                          color: VesmoColors.simInk,
                        ),
                      )),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                bottom: 0,
                child: Text(
                  subtitle,
                  style: ui(12, color: const Color(0xFF4A4A4A)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The app's logo with the country's flag as a badge on its top-right
/// corner. Screen readers skip it: the line under the number names both.
class _AppBadge extends StatelessWidget {
  const _AppBadge({required this.slug, required this.name, required this.iso});
  final String slug, name, iso;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      key: const ValueKey('sim-logo'),
      width: 44,
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ServiceAvatar(slug: slug, name: name, size: 44),
          if (Flag.isKnown(iso))
            Positioned(
              right: -7,
              top: -7,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFEDEDED)),
                child: Flag(iso, size: 20),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 46,
    height: 36,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(7),
      gradient: const LinearGradient(
        colors: [Color(0xFFD8D8D8), Color(0xFFA9A9A9)],
      ),
      border: Border.all(color: const Color(0xFF9A9A9A)),
    ),
    child: Center(
      child: Container(
        width: 18,
        height: 22,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: const Color(0xFF8F8F8F)),
        ),
      ),
    ),
  );
}

/// A card with the top-right corner cut off, like a SIM.
class _SimClip extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    const r = 16.0;
    final cut = s.width * 0.14;
    return Path()
      ..moveTo(r, 0)
      ..lineTo(s.width - cut, 0)
      ..lineTo(s.width, cut)
      ..lineTo(s.width, s.height - r)
      ..quadraticBezierTo(s.width, s.height, s.width - r, s.height)
      ..lineTo(r, s.height)
      ..quadraticBezierTo(0, s.height, 0, s.height - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
