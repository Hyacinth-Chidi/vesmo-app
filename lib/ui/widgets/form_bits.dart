import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/vesmo_api.dart';
import '../theme.dart';
import '../motion/sheet.dart';

/// Message for an error thrown by the API (or anything else).
String errorText(Object e) => e is ApiException ? e.message : 'Something went wrong. Please try again.';

/// A plain titled page for the sign-in flows.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.title, this.intro, required this.children});
  final String title;
  final String? intro;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // Opened as a sheet (the usual way): a compact form, no app bar.
    if (ModalRoute.of(context) is VesmoSheetRoute) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: ui(22, weight: 600)),
          if (intro != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(intro!, style: ui(13.5, color: VesmoColors.muted, height: 1.45))),
          const SizedBox(height: 18),
          ...children,
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Text(title, style: ui(28, weight: 500)),
            if (intro != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(intro!, style: ui(14, color: VesmoColors.muted))),
            const SizedBox(height: 24),
            ...children,
          ],
        ),
      ),
    );
  }
}

class LabeledField extends StatefulWidget {
  const LabeledField({super.key, required this.label, required this.controller, this.obscure = false, this.keyboard, this.hint, this.formatters, this.autofill});
  final String label;
  final TextEditingController controller;
  /// A password: hidden as typed, with an eye button to show it.
  final bool obscure;
  final TextInputType? keyboard;
  final String? hint;
  final List<TextInputFormatter>? formatters;
  final Iterable<String>? autofill;

  @override
  State<LabeledField> createState() => _LabeledFieldState();
}

class _LabeledFieldState extends State<LabeledField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: widget.controller,
        obscureText: widget.obscure && !_shown,
        keyboardType: widget.keyboard,
        inputFormatters: widget.formatters,
        autofillHints: widget.autofill,
        style: ui(15),
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.hint,
          helperStyle: ui(12, color: VesmoColors.faint),
          suffixIcon: widget.obscure ? EyeButton(shown: _shown, onPressed: () => setState(() => _shown = !_shown)) : null,
        ),
      ),
    );
  }
}

/// The eye on a password field: shows what was typed, or hides it again.
class EyeButton extends StatelessWidget {
  const EyeButton({super.key, required this.shown, required this.onPressed});
  final bool shown;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: shown ? 'Hide password' : 'Show password',
        onPressed: onPressed,
        icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: VesmoColors.muted),
      );
}

class ErrorLine extends StatelessWidget {
  const ErrorLine(this.message, {super.key});
  final String? message;
  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(message!, style: ui(13, color: VesmoColors.danger)));
}

final digitsOnly6 = <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)];
