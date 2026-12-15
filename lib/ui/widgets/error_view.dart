import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../../api/vesmo_api.dart';
import 'form_bits.dart';
import 'toast.dart';

/// An error message with a "Try again" button. With no connection, the
/// message shows as a toast instead and only "Try again" stays on screen.
class ErrorView extends StatefulWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  State<ErrorView> createState() => _ErrorViewState();
}

class _ErrorViewState extends State<ErrorView> {
  bool get _offline => widget.error is ApiException && (widget.error as ApiException).code == 'network';

  @override
  void initState() {
    super.initState();
    _toastIfOffline();
  }

  @override
  void didUpdateWidget(ErrorView old) {
    super.didUpdateWidget(old);
    if (!identical(old.error, widget.error)) _toastIfOffline();
  }

  void _toastIfOffline() {
    if (!_offline) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showToast(context, errorText(widget.error), kind: ToastKind.error);
    });
  }

  @override
  Widget build(BuildContext context) {
    final retry = OutlinedButton(onPressed: widget.onRetry, style: OutlinedButton.styleFrom(minimumSize: const Size(140, 44)), child: const Text('Try again'));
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
