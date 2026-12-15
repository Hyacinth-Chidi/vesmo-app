import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../../api/vesmo_api.dart';
import '../../state/connection.dart';
import '../../state/providers.dart';
import 'form_bits.dart';
import 'toast.dart';

/// How long a screen that couldn't reach Vesmo waits before trying again on
/// its own, for when the phone gives no sign (Wi-Fi joined but not online yet).
const autoRetryAfter = Duration(seconds: 10);

/// When the last automatic retry started. A "no connection" error soon after
/// one stays quiet: the customer has already been told.
final _autoRetryAtProvider = NotifierProvider<_Stamp, DateTime?>(_Stamp.new);

class _Stamp extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;
  void set(DateTime? at) => state = at;
}

const _quietFor = Duration(seconds: 30);

/// An error message with a "Try again" button. With no connection, the
/// message shows as a toast instead and only "Try again" stays on screen;
/// the screen then reloads by itself when the connection comes back, or
/// after [autoRetryAfter].
class ErrorView extends ConsumerStatefulWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  ConsumerState<ErrorView> createState() => _ErrorViewState();
}

class _ErrorViewState extends ConsumerState<ErrorView> {
  Timer? _timer;

  bool get _offline => widget.error is ApiException && (widget.error as ApiException).code == 'network';

  @override
  void initState() {
    super.initState();
    ref.listenManual(connectionBackProvider, (_, _) {
      if (_offline) _retry(auto: true);
    });
    _onError();
  }

  @override
  void didUpdateWidget(ErrorView old) {
    super.didUpdateWidget(old);
    if (!identical(old.error, widget.error)) _onError();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onError() {
    _timer?.cancel();
    if (!_offline) return;
    _timer = Timer(autoRetryAfter, () => _retry(auto: true));
    final at = ref.read(_autoRetryAtProvider);
    if (at != null && ref.read(clockProvider)().difference(at) < _quietFor) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showToast(context, errorText(widget.error), kind: ToastKind.error);
    });
  }

  void _retry({required bool auto}) {
    if (!mounted) return;
    _timer?.cancel();
    ref.read(_autoRetryAtProvider.notifier).set(auto ? ref.read(clockProvider)() : null);
    widget.onRetry();
  }

  @override
  Widget build(BuildContext context) {
    final retry = OutlinedButton(
      onPressed: () => _retry(auto: false),
      style: OutlinedButton.styleFrom(minimumSize: const Size(140, 44)),
      child: const Text('Try again'),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      child: _offline
          ? Center(child: retry)
          : Column(
              children: [
                Text(errorText(widget.error), textAlign: TextAlign.center, style: ui(14, color: VesmoColors.muted)),
                const SizedBox(height: 12),
                retry,
              ],
            ),
    );
  }
}

/// A dark rounded panel, as in the reference design.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = EdgeInsets.zero});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: VesmoColors.panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: VesmoColors.line),
        ),
        // Its own transparent Material, so tap ripples inside show above the panel colour.
        child: Material(type: MaterialType.transparency, child: Padding(padding: padding, child: child)),
      );
}
