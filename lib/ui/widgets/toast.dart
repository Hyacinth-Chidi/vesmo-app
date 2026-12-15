import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/springs.dart';
import '../theme.dart';

enum ToastKind { success, info, error }

OverlayEntry? _current;

/// A short message that drops from under the status bar like an iPhone
/// notification, stays a moment and slides back up; flick it up to send it
/// away sooner. A new toast replaces the one showing.
void showToast(BuildContext context, String message, {ToastKind kind = ToastKind.info, Duration stay = const Duration(milliseconds: 2800)}) =>
    _show(Overlay.maybeOf(context, rootOverlay: true), message, kind, stay);

typedef Toaster = void Function(String message, {ToastKind kind});

/// Grabs the toast layer now, for a toast shown after an await (when the
/// screen's context may be gone).
Toaster toaster(BuildContext context) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  return (message, {kind = ToastKind.info}) => _show(overlay, message, kind, const Duration(milliseconds: 2800));
}

void _show(OverlayState? overlay, String message, ToastKind kind, Duration stay) {
  if (overlay == null || !overlay.mounted) return;
  if (_current?.mounted ?? false) _current!.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _Toast(message: message, kind: kind, stay: stay, onGone: () {
    if (entry.mounted) entry.remove();
    if (identical(_current, entry)) _current = null;
  }));
  _current = entry;
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  const _Toast({required this.message, required this.kind, required this.stay, required this.onGone});
  final String message;
  final ToastKind kind;
  final Duration stay;
  final VoidCallback onGone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final AnimationController _drop = AnimationController.unbounded(vsync: this);
  Timer? _timer;
  bool _leaving = false;
  final _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (reduceMotion(context)) {
        _drop.value = 1;
      } else {
        _drop.animateWith(SpringSimulation(VesmoSprings.enter, 0, 1, 0, snapToEnd: true));
      }
    });
    _timer = Timer(widget.stay, _leave);
  }

  void _leave([double velocity = 0]) {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    if (reduceMotion(context)) {
      widget.onGone();
      return;
    }
    _drop.animateWith(SpringSimulation(VesmoSprings.release, _drop.value, 0, velocity, snapToEnd: true)).whenCompleteOrCancel(() {
      if (mounted) widget.onGone();
    });
  }

  double get _height => (_key.currentContext?.size?.height ?? 60).clamp(1.0, double.infinity);

  @override
  void dispose() {
    _timer?.cancel();
    _drop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 8;
    final pill = GestureDetector(
      key: _key,
      onVerticalDragUpdate: (d) {
        if (_leaving) return;
        _drop.value = (_drop.value + d.primaryDelta! / (_height + top)).clamp(0.0, 1.0);
      },
      onVerticalDragEnd: (d) {
        final v = (d.primaryVelocity ?? 0) / (_height + top);
        if (v < -.8 || _drop.value < .6) {
          _leave(v);
        } else if (!_leaving) {
          _drop.animateWith(SpringSimulation(VesmoSprings.release, _drop.value, 1, v, snapToEnd: true));
        }
      },
      child: Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey('toast'),
          padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
          decoration: BoxDecoration(
            color: const Color(0xFF161616),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF2E2E2E)),
            boxShadow: const [BoxShadow(color: Color(0xE6000000), blurRadius: 30, offset: Offset(0, 16), spreadRadius: -10)],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _icon(widget.kind),
            const SizedBox(width: 10),
            Flexible(child: Text(widget.message, style: ui(13.5, color: VesmoColors.text, height: 1.35))),
          ]),
        ),
      ),
    );
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            type: MaterialType.transparency,
            child: AnimatedBuilder(
              animation: _drop,
              child: pill,
              builder: (context, child) {
                final v = _drop.value;
                // Slides down from above the screen's top edge (in its own heights).
                return Opacity(
                  opacity: v.clamp(0.0, 1.0),
                  child: FractionalTranslation(translation: Offset(0, -(1 - v) * 2.2), child: child),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Black and white for a tick, grey for a notice, red for an error. No green.
Widget _icon(ToastKind kind) {
  final (bg, ring, Widget mark) = switch (kind) {
    ToastKind.success => (const Color(0xFFF5F5F5), const Color(0xFFF5F5F5), const Icon(Icons.check_rounded, size: 15, color: Color(0xFF111111))),
    ToastKind.info => (const Color(0xFF232323), const Color(0xFF333333), Text('i', style: ui(13, weight: 800, color: const Color(0xFFCFCFCF)))),
    ToastKind.error => (const Color(0xFF2E1416), const Color(0xFF4A2226), Text('!', style: ui(13, weight: 800, color: const Color(0xFFFF6B6F)))),
  };
  return Container(
    key: ValueKey('toast-icon-${kind.name}'),
    width: 22,
    height: 22,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: ring)),
    child: mark,
  );
}
