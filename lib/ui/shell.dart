import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';
import 'motion/pressable.dart';
import 'motion/springs.dart';
import 'theme.dart';

/// The tab scaffold with the floating pill menu from the reference design.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;
  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Coming back to the app refreshes the account: balance and support replies.
    _life = AppLifecycleListener(onResume: () => ref.read(sessionProvider.notifier).refreshMe().ignore());
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  StatefulNavigationShell get shell => widget.shell;


  @override
  Widget build(BuildContext context) {
    final supportDot = ref.watch(sessionProvider.select((s) => (s.me?.supportUnread ?? 0) > 0));
    // "You were signed out" and similar session notices, shown on whichever tab is open.
    ref.listen(sessionProvider.select((s) => s.notice), (_, notice) {
      if (notice == null) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
      ref.read(sessionProvider.notifier).clearNotice();
    });
    return Scaffold(
      body: shell,
      extendBody: true,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.only(bottom: 12),
        // Wide and centred: 16 px from each edge, at most 420 px on big screens.
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _TabBar(
                index: shell.currentIndex,
                supportDot: supportDot,
                onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _tabs = [
  ('Numbers', Icons.home_outlined, Icons.home_rounded),
  ('Orders', Icons.smartphone_outlined, Icons.smartphone),
  ('Wallet', Icons.account_balance_wallet_outlined, Icons.account_balance_wallet),
  ('Account', Icons.person_outline, Icons.person),
];

/// The floating pill menu. The open tab grows into a dark capsule with its
/// name; the capsule springs to the tapped tab, and the room flows with it.
class _TabBar extends StatefulWidget {
  const _TabBar({required this.index, required this.supportDot, required this.onTap});
  final int index;
  final bool supportDot;
  final ValueChanged<int> onTap;

  @override
  State<_TabBar> createState() => _TabBarState();
}

class _TabBarState extends State<_TabBar> with SingleTickerProviderStateMixin {
  static const _height = 46.0;

  /// The open tab is this much wider than a closed one (1 + _grow times).
  static const _grow = .9;
  late final AnimationController _pos = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());

  @override
  void didUpdateWidget(_TabBar old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    if (reduceMotion(context)) {
      _pos.value = widget.index.toDouble();
    } else {
      _pos.springTo(widget.index.toDouble(), VesmoSprings.tab, velocity: _pos.velocity);
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('tab-bar'),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(_height / 2 + 5),
          border: Border.all(color: VesmoColors.line),
        ),
        child: LayoutBuilder(
          builder: (context, c) => AnimatedBuilder(
            animation: _pos,
            builder: (context, _) {
              final p = _pos.value;
              final n = _tabs.length;
              // How open each tab is: 1 at the highlight, falling to 0 one tab away.
              final open = [for (var i = 0; i < n; i++) max(0.0, 1 - (p - i).abs())];
              final weights = [for (final o in open) 1 + _grow * o];
              final sum = weights.reduce((a, b) => a + b);
              final widths = [for (final w in weights) c.maxWidth * w / sum];
              final lefts = <double>[];
              var x = 0.0;
              for (final w in widths) {
                lefts.add(x);
                x += w;
              }
              final lo = p.floor().clamp(0, n - 1), hi = p.ceil().clamp(0, n - 1);
              final f = (p - p.floor()).clamp(0.0, 1.0);
              final capLeft = lefts[lo] + (lefts[hi] - lefts[lo]) * f;
              final capWidth = widths[lo] + (widths[hi] - widths[lo]) * f;
              return SizedBox(
                height: _height,
                child: Stack(children: [
                  Positioned(
                    left: capLeft,
                    top: 0,
                    width: capWidth,
                    height: _height,
                    child: Transform.scale(
                      scaleX: 1 + min(.12, _pos.velocity.abs() * .02),
                      child: Container(
                        key: const ValueKey('tab-highlight'),
                        decoration: BoxDecoration(color: const Color(0xFF2C2C2C), borderRadius: BorderRadius.circular(_height / 2)),
                      ),
                    ),
                  ),
                  for (var i = 0; i < n; i++)
                    Positioned(left: lefts[i], top: 0, width: widths[i], height: _height, child: _tab(i, open[i])),
                ]),
              );
            },
          ),
        ),
      );

  Widget _tab(int i, double openness) {
    final on = widget.index == i;
    final label = _tabs[i].$1;
    final color = Color.lerp(const Color(0xFF7A7A7A), VesmoColors.text, openness)!;
    final icon = Stack(clipBehavior: Clip.none, children: [
      Icon(on ? _tabs[i].$3 : _tabs[i].$2, size: 21, color: color),
      if (i == 3 && widget.supportDot)
        Positioned(
          right: -3,
          top: -2,
          child: Container(
            key: const ValueKey('account-tab-dot'),
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: VesmoColors.success,
              border: Border.all(color: const Color(0xFF1A1A1A), width: 1.5),
            ),
          ),
        ),
    ]);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          scale: .92,
          child: InkWell(
            borderRadius: BorderRadius.circular(_height / 2),
            onTap: () => widget.onTap(i),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              icon,
              if (openness > .02)
                Flexible(
                  child: Opacity(
                    opacity: Curves.easeIn.transform(openness),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: ui(13.5, weight: 600, color: color)),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
