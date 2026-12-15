import 'package:material_ui/material_ui.dart';

import '../motion/springs.dart';
import 'error_view.dart' show Panel;

/// Placeholder blocks shaped like what's loading, with one slow silver sweep
/// across them (still when motion is reduced). Screen readers hear "Loading"
/// once, not every block.
class SkeletonGroup extends StatefulWidget {
  const SkeletonGroup({super.key, required this.child});
  final Widget child;

  @override
  State<SkeletonGroup> createState() => _SkeletonGroupState();
}

class _SkeletonGroupState extends State<SkeletonGroup> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: 'Loading',
        child: ExcludeSemantics(child: _Sweep(animation: _sweep, child: widget.child)),
      );
}

class _Sweep extends InheritedWidget {
  const _Sweep({required this.animation, required super.child});
  final Animation<double> animation;
  @override
  bool updateShouldNotify(_Sweep old) => old.animation != animation;
}

/// One placeholder block. Inside a [SkeletonGroup] it shares the group's sweep.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, this.width, required this.height, this.radius = 7, this.circle = false});
  final double? width;
  final double height, radius;
  final bool circle;

  static const _base = Color(0xFF1B1B1B), _shine = Color(0xFF2B2B2B);

  @override
  Widget build(BuildContext context) {
    final sweep = context.dependOnInheritedWidgetOfExactType<_Sweep>()?.animation;
    BoxDecoration paint(double t) => BoxDecoration(
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(radius),
          gradient: LinearGradient(
            colors: const [_base, _shine, _base],
            stops: const [.35, .5, .65],
            transform: _Slide(t),
          ),
        );
    final box = SizedBox(width: width, height: height);
    if (sweep == null) return DecoratedBox(decoration: paint(-1), child: box);
    return AnimatedBuilder(animation: sweep, builder: (_, child) => DecoratedBox(decoration: paint(sweep.value * 2 - 1), child: child), child: box);
  }
}

class _Slide extends GradientTransform {
  const _Slide(this.t);
  final double t;
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(bounds.width * t * 1.6, 0, 0);
}

/// Rows like the app's lists: a tile or flag, two lines, a price on the right.
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, this.rows = 6, this.leading = true, this.circleLeading = false, this.trailing = true});
  final int rows;
  final bool leading, circleLeading, trailing;

  @override
  Widget build(BuildContext context) => SkeletonGroup(
        child: Panel(
          child: Column(children: [
            for (var i = 0; i < rows; i++) ...[
              if (i > 0) const Divider(height: 1, color: Color(0xFF232323)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(children: [
                  if (leading) ...[
                    SkeletonBlock(width: 36, height: 36, radius: 10, circle: circleLeading),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      FractionallySizedBox(widthFactor: i.isEven ? .55 : .42, child: const SkeletonBlock(height: 12)),
                      const SizedBox(height: 7),
                      FractionallySizedBox(widthFactor: i.isEven ? .32 : .38, child: const SkeletonBlock(height: 9)),
                    ]),
                  ),
                  if (trailing) const SkeletonBlock(width: 38, height: 12),
                ]),
              ),
            ],
          ]),
        ),
      );
}
