import 'package:flutter/physics.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../state/play_purchases.dart';
import '../state/providers.dart';
import 'motion/pressable.dart';
import 'motion/springs.dart';
import 'screens/top_up_sheet.dart';
import 'theme.dart';
import 'widgets/toast.dart';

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
    // Connect to the server now, so the first real request is quick.
    ref.read(apiProvider).warmUp().ignore();
    // Coming back to the app refreshes the account: balance and support replies.
    _life = AppLifecycleListener(onResume: () => ref.read(sessionProvider.notifier).refreshMe().ignore());
    // Listen to Google Play from the start, and send it any purchase left unfinished.
    ref.read(playPurchasesProvider.notifier).start();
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
      showToast(context, notice);
      ref.read(sessionProvider.notifier).clearNotice();
    });
    // Google Play purchases settle in the background, so their news shows on whichever tab is open.
    ref.listen(playPurchasesProvider, (_, event) {
      switch (event) {
        case PlayReceived(:final credits):
          showTopUpReceived(context, credits);
        case PlayPending():
          showToast(context, 'Payment pending. Your vCredits arrive when Google confirms it.');
        case PlayOtherAccount():
          showToast(context, 'This purchase belongs to another Vesmo account. Sign in to that account to receive it.',
              kind: ToastKind.error);
        case PlayFailed(:final message):
          showToast(context, message, kind: ToastKind.error);
        case null:
          break;
      }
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
                onTap: (i) {
                  // Every visit to the wallet sends Google Play any purchase left unfinished.
                  if (i == _walletTab && i != shell.currentIndex) ref.read(playPurchasesProvider.notifier).restore().ignore();
                  shell.goBranch(i, initialLocation: i == shell.currentIndex);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _tabs = [
  ('Services', Icons.home_outlined, Icons.home_rounded),
  ('Orders', Icons.smartphone_outlined, Icons.smartphone),
  ('Wallet', Icons.account_balance_wallet_outlined, Icons.account_balance_wallet),
  ('Account', Icons.person_outline, Icons.person),
];
final _walletTab = _tabs.indexWhere((t) => t.$1 == 'Wallet');

/// The floating pill menu. The open tab grows into a dark capsule with its
/// name. Switching moves room only between the tab you leave and the tab you
/// tap, on a spring with no bounce: the tabs in between slide one way and
/// never open, so nothing shakes.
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
  static final _move = SpringDescription.withDurationAndBounce(duration: const Duration(milliseconds: 360));

  /// Moving from tab _from to tab _to; _t runs 0 → 1.
  late int _from = widget.index, _to = widget.index;
  late final AnimationController _t = AnimationController(vsync: this, value: 1);

  @override
  void didUpdateWidget(_TabBar old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    // A tap mid-move starts from whichever tab is more open right now.
    _from = _t.value < .5 ? _from : _to;
    _to = widget.index;
    if (reduceMotion(context) || _from == _to) {
      _from = _to;
      _t.value = 1;
      return;
    }
    _t.value = 0;
    _t.animateWith(SpringSimulation(_move, 0, 1, 0, snapToEnd: true));
  }

  @override
  void dispose() {
    _t.dispose();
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
            animation: _t,
            builder: (context, _) {
              final t = _t.value.clamp(0.0, 1.0);
              final n = _tabs.length;
              // How open each tab is: only the tab you leave and the one you tap change.
              final open = [
                for (var i = 0; i < n; i++)
                  i == _to ? (i == _from ? 1.0 : t) : (i == _from ? 1 - t : 0.0),
              ];
              final weights = [for (final o in open) 1 + _grow * o];
              final sum = weights.reduce((a, b) => a + b);
              final widths = [for (final w in weights) c.maxWidth * w / sum];
              final lefts = <double>[];
              var x = 0.0;
              for (final w in widths) {
                lefts.add(x);
                x += w;
              }
              final capLeft = lefts[_from] + (lefts[_to] - lefts[_from]) * t;
              final capWidth = widths[_from] + (widths[_to] - widths[_from]) * t;
              return SizedBox(
                height: _height,
                child: Stack(children: [
                  Positioned(
                    left: capLeft,
                    top: 0,
                    width: capWidth,
                    height: _height,
                    child: Container(
                      key: const ValueKey('tab-highlight'),
                      decoration: BoxDecoration(color: const Color(0xFF2C2C2C), borderRadius: BorderRadius.circular(_height / 2)),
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
              // The name unrolls with the tab's width instead of popping in.
              if (openness > 0)
                Flexible(
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: openness,
                      child: Opacity(
                        opacity: Curves.easeIn.transform(openness),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: ui(13.5, weight: 600, color: color)),
                        ),
                      ),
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
