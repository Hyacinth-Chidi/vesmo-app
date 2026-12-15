import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../config.dart';
import '../motion/pressable.dart';
import '../motion/sheet.dart';
import '../theme.dart';

/// How a checkout ended: Korapay sent the customer to our return address, or
/// they closed the sheet. Either way the wallet asks the server what happened.
enum CheckoutEnd { returned, closed }

/// Where the backend tells Korapay to send the customer afterwards.
final korapayReturnUrl = Uri.parse('$apiBase/v1/payments/korapay/return');

/// Opens a Korapay checkout inside the app. Replaced in tests (a web view
/// can't run there).
final checkoutProvider = Provider<Future<CheckoutEnd> Function(BuildContext, Uri)>(
  (ref) => (context, url) async =>
      await showVesmoSheet<CheckoutEnd>(context, builder: (_) => CheckoutSheet(url: url, returnUrl: korapayReturnUrl)) ??
      CheckoutEnd.closed,
);

enum CheckoutStep { stay, finish, outside }

/// What to do with a page the checkout wants to open. Korapay's pages, card
/// checks and bank pages stay in the sheet; our return address finishes it;
/// links meant for another app (a bank app, a USSD code) open that app.
CheckoutStep checkoutStep(Uri url, Uri returnUrl) {
  if (url.scheme == returnUrl.scheme && url.host == returnUrl.host && url.path == returnUrl.path) return CheckoutStep.finish;
  const web = {'http', 'https', 'about', 'data', 'blob', 'javascript'};
  return web.contains(url.scheme) ? CheckoutStep.stay : CheckoutStep.outside;
}

/// Korapay's checkout page in a Vesmo sheet: a header with a close button, a
/// thin loading bar, then the page. Closes itself once the payment is done.
class CheckoutSheet extends StatefulWidget {
  const CheckoutSheet({super.key, required this.url, required this.returnUrl});
  final Uri url, returnUrl;

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  late final WebViewController _web;
  int _progress = 0;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        // Some redirects (after a form post) skip onNavigationRequest on
        // Android; catch the return address as its page starts instead.
        onPageStarted: (u) {
          final url = Uri.tryParse(u);
          if (url != null && checkoutStep(url, widget.returnUrl) == CheckoutStep.finish) _finish();
        },
        onNavigationRequest: (request) {
          final url = Uri.tryParse(request.url);
          if (url == null) return NavigationDecision.prevent;
          switch (checkoutStep(url, widget.returnUrl)) {
            case CheckoutStep.finish:
              _finish();
              return NavigationDecision.prevent;
            case CheckoutStep.outside:
              launchUrl(url, mode: LaunchMode.externalApplication).ignore();
              return NavigationDecision.prevent;
            case CheckoutStep.stay:
              return NavigationDecision.navigate;
          }
        },
      ))
      ..loadRequest(widget.url);
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    Navigator.of(context).pop(CheckoutEnd.returned);
  }

  @override
  Widget build(BuildContext context) {
    // Room above the keyboard (the sheet sits on top of it).
    final view = MediaQueryData.fromView(View.of(context));
    final height = (view.size.height - view.padding.top - view.viewInsets.bottom - 24).clamp(320.0, double.infinity);
    return SizedBox(
      height: height - 33, // the sheet's grab handle sits above this
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
          child: Row(children: [
            const Icon(Icons.lock_outline_rounded, size: 16, color: VesmoColors.muted),
            const SizedBox(width: 8),
            Expanded(child: Text('Pay with Korapay', style: ui(16, weight: 600))),
            Pressable(
              scale: .9,
              child: IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(CheckoutEnd.closed),
                icon: const Icon(Icons.close_rounded, color: VesmoColors.text),
              ),
            ),
          ]),
        ),
        SizedBox(
          height: 2,
          child: AnimatedOpacity(
            opacity: _progress < 100 ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: LinearProgressIndicator(value: _progress / 100, backgroundColor: Colors.transparent, color: VesmoColors.text),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            // The page gets every touch, so it scrolls instead of dragging the sheet.
            child: WebViewWidget(
              controller: _web,
              gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
            ),
          ),
        ),
      ]),
    );
  }
}
