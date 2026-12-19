import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/pressable.dart';
import '../../api/vesmo_api.dart';
import '../../format.dart';
import '../../names.dart';
import '../../state/providers.dart';
import '../../state/snapshots.dart';
import '../motion/pop_in.dart';
import '../motion/springs.dart';
import '../theme.dart';
import '../widgets/error_view.dart';
import '../widgets/form_bits.dart';
import '../widgets/code_digits.dart';
import '../widgets/sim_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/toast.dart';

/// The number screen: watches the order until a code arrives.
class OrderScreen extends ConsumerStatefulWidget {
  const OrderScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends ConsumerState<OrderScreen> with SingleTickerProviderStateMixin {
  static const pollEvery = Duration(seconds: 3);
  Order? _order;
  Object? _error;
  Timer? _poll, _tick;
  late final AppLifecycleListener _life;
  bool _busy = false;

  /// Whether the order had a code last time we looked (null before the first look).
  bool? _hadCode;

  /// True once a code arrived while this screen was open: it then pops in.
  bool _reveal = false;
  late final AnimationController _bump = AnimationController.unbounded(vsync: this);

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: _refresh);
    // Start from the copy the phone kept: the number and its last code show
    // at once, offline too; _refresh then brings it up to date.
    final saved = ref.read(snapshotsProvider).order(widget.id);
    if (saved != null) {
      _order = saved;
      _noteCode(saved);
    }
    _refresh();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (_order?.isActive ?? false)) setState(() {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    _life.dispose();
    _bump.dispose();
    super.dispose();
  }

  /// The signed-in account, to tell whether an answer still belongs to it.
  String? get _account => ref.read(sessionProvider).me?.id;

  /// Saves [o] as the phone's copy, unless the account that asked for it has
  /// since signed out (or been replaced): it mustn't land in the next one's.
  void _keep(Order o, String? account) {
    if (_account == account) ref.read(snapshotsProvider).saveOrder(o);
  }

  Future<void> _refresh() async {
    final account = _account;
    try {
      final o = await ref.read(apiProvider).order(widget.id);
      if (!mounted) return;
      _keep(o, account);
      _noteCode(o);
      setState(() {
        _order = o;
        _error = null;
      });
      _schedule();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      if (_order != null && isOffline(e)) {
        // Showing the saved copy offline: OfflineRetry retries when the
        // connection comes back, instead of asking every 3 seconds.
        _poll?.cancel();
        return;
      }
      _schedule();
    }
  }

  void _schedule() {
    _poll?.cancel();
    if (_order == null || _order!.isActive) _poll = Timer(pollEvery, _refresh);
  }

  /// The first time a code shows up while this screen is open: the code pops
  /// in, its digits drop, the SIM card bumps and the phone buzzes once.
  void _noteCode(Order o) {
    final has = o.sms.isNotEmpty, had = _hadCode;
    _hadCode = has || (had ?? false);
    if (had == null || had || !has) return;
    _reveal = true;
    HapticFeedback.mediumImpact();
    if (!reduceMotion(context)) _bump.animateWith(SpringSimulation(VesmoSprings.bump, 0, 0, 7));
  }

  void _adopt(Order o, String? account) {
    _keep(o, account);
    _noteCode(o);
    setState(() => _order = o);
    _schedule();
    ref.read(sessionProvider.notifier).refreshMe().ignore();
  }

  Future<void> _act(Future<Order> Function() call) async {
    final account = _account;
    setState(() => _busy = true);
    try {
      _adopt(await call(), account);
    } catch (e) {
      if (mounted) {
        showToast(context, errorText(e), kind: ToastKind.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            Pressable(child: TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep it'),
            )),
            Pressable(child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(yes),
            )),
          ],
        ),
      ) ??
      false;

  /// "Report a problem" opens a support message about this number.
  void _reportProblem() => context.push('/help/new?order=${Uri.encodeComponent(widget.id)}');


  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    showToast(context, '$what copied', kind: ToastKind.success, stay: const Duration(seconds: 2));
  }

  @override
  Widget build(BuildContext context) {
    final o = _order;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your number'),
        actions: [
          Pressable(scale: .85, child: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          )),
        ],
      ),
      body: o == null
          ? (_error != null
                ? ErrorView(error: _error!, onRetry: _refresh)
                : const _OrderSkeleton())
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _body(o)),
              // Showing the saved copy: say once there's no connection, and
              // refresh when it comes back. Outside the list, which builds
              // only what is near the screen.
              if (_error != null) OfflineRetry(error: _error!, onRetry: _refresh),
            ]),
    );
  }

  Widget _body(Order o) {
    final now = ref.read(clockProvider)();
    final left = o.expiresAt?.difference(now);
    final service = prettyName(o.service);
    final hasSms = o.sms.isNotEmpty;
    final latest = hasSms
        ? (o.sms.toList()..sort((a, b) => b.receivedAt.compareTo(a.receivedAt)))
        : const <Sms>[];
    final code = latest
        .map((s) => s.code)
        .where((c) => c.isNotEmpty)
        .firstOrNull;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
          children: [
            SimCard(
              phone: o.phone,
              subtitle: '$service in ${prettyName(o.country)}',
              serviceSlug: o.service,
              serviceName: service,
              countryIso: o.countryIso,
              left: o.isActive ? left : null,
              onCopy: o.phone.isEmpty ? null : () => _copy(o.phone, 'Number'),
              bump: _bump,
            ),
            const SizedBox(height: 22),
            ..._status(o, left, service, code, latest),
            const SizedBox(height: 18),
            ..._actions(o, hasSms, code),
          ],
        ),
      ),
    );
  }

  List<Widget> _status(
    Order o,
    Duration? left,
    String service,
    String? code,
    List<Sms> latest,
  ) {
    switch (o.status) {
      case 'REFUNDED':
        return [
          _note(
            'Refunded — ${formatCredits(o.credits)} are back in your wallet.',
            VesmoColors.success,
          ),
        ];
      case 'FAILED':
        return [
          _note(
            "This number couldn't be bought. Your vCredits were returned.",
            VesmoColors.muted,
          ),
        ];
    }
    if (latest.isEmpty) {
      if (left != null && left.isNegative) {
        return [
          _note(
            "Time's up — if no code came, your vCredits are on their way back.",
            VesmoColors.warning,
          ),
        ];
      }
      return [
        Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Flexible(child: Text('Waiting for the code…', style: ui(16, weight: 500))),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Use this number on $service now. The code will appear here.',
          style: ui(13, color: VesmoColors.muted),
        ),
      ];
    }
    return [
      PopIn(
        animate: _reveal,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Code from $service', style: ui(13, color: VesmoColors.muted)),
          const SizedBox(height: 4),
          if (code != null) CodeDigits(code, style: codeStyle(size: 40), animate: _reveal),
          for (final s in latest)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '“${s.text}”',
                style: ui(13, color: VesmoColors.muted, height: 1.45),
              ),
            ),
        ]),
      ),
    ];
  }

  Widget _note(String text, Color color) =>
      Text(text, style: ui(15, weight: 500, color: color));

  List<Widget> _actions(Order o, bool hasSms, String? code) {
    final tiles = <Widget>[];
    if (o.isActive && o.canCancel) {
      tiles.add(
        Pressable(child: OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  if (await _confirm(
                    'Cancel this number?',
                    'Cancel this number? Your ${formatCredits(o.credits)} come back.',
                    'Cancel number',
                  )) {
                    await _act(() => ref.read(apiProvider).cancel(o.id));
                  }
                },
          child: const Text('Cancel'),
        )),
      );
    }
    if (o.isActive && !hasSms) {
      tiles.add(
        Pressable(child: OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  if (await _confirm(
                    'Number already used?',
                    'Tell us the app says this number is taken. Your ${formatCredits(o.credits)} come back.',
                    'Yes, refund me',
                  )) {
                    await _act(() => ref.read(apiProvider).reportUsed(o.id));
                  }
                },
          child: const Text('Number already used'),
        )),
      );
    }
    if (hasSms) {
      tiles.add(
        Pressable(child: OutlinedButton(
          onPressed: _reportProblem,
          child: const Text('Report a problem'),
        )),
      );
    }
    if (o.isActive && hasSms) {
      tiles.add(
        Pressable(child: OutlinedButton(
          onPressed: _busy
              ? null
              : () => _act(() => ref.read(apiProvider).done(o.id)),
          child: const Text('Done'),
        )),
      );
    }
    return [
      if (code != null) ...[
        Pressable(child: FilledButton(
          onPressed: () => _copy(code, 'Code'),
          child: const Text('Copy code'),
        )),
        const SizedBox(height: 10),
      ],
      for (final t in tiles)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: t),
    ];
  }
}

/// The number screen while it loads: the SIM card's shape, then the code.
class _OrderSkeleton extends StatelessWidget {
  const _OrderSkeleton();
  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
        // Short screens: scroll rather than overflow.
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SkeletonGroup(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(aspectRatio: 1.6, child: SkeletonBlock(height: double.infinity, radius: 22)),
            SizedBox(height: 26),
            SkeletonBlock(width: 120, height: 11),
            SizedBox(height: 12),
            SkeletonBlock(width: 220, height: 40, radius: 10),
            SizedBox(height: 22),
            SkeletonBlock(height: 52, radius: 26),
          ]),
        ),
      );
}
