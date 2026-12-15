import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/pressable.dart';
import '../../state/providers.dart';
import '../theme.dart';
import '../widgets/form_bits.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, required this.onDone, this.onSignIn, this.onNotNow});
  final VoidCallback onDone;

  /// "I have an account" and "Not now", shown when given (the sign-up sheet).
  final VoidCallback? onSignIn, onNotNow;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  @override
  void initState() {
    super.initState();
    // Typing takes a while; have the connection ready for the button.
    ref.read(apiProvider).warmUp().ignore();
  }

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).register(_email.text.trim(), _password.text, _name.text.trim());
      if (mounted) widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Create your account',
      intro: "We'll email you a code to confirm your address.",
      children: [
        LabeledField(label: 'Name', controller: _name, autofill: const [AutofillHints.name]),
        LabeledField(label: 'Email', controller: _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email]),
        LabeledField(label: 'Password', controller: _password, obscure: true, hint: '8 to 72 characters', autofill: const [AutofillHints.newPassword]),
        ErrorLine(_error),
        Pressable(child: FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Creating…' : 'Create account'))),
        if (widget.onSignIn != null || widget.onNotNow != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            // One line; shrinks rather than overflow with very large text.
            child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (widget.onSignIn != null) Pressable(scale: .94, child: TextButton(onPressed: widget.onSignIn, child: const Text('I have an account'))),
              if (widget.onSignIn != null && widget.onNotNow != null) Text('·', style: ui(14, color: VesmoColors.faint)),
              if (widget.onNotNow != null) Pressable(scale: .94, child: TextButton(onPressed: widget.onNotNow, child: const Text('Not now'))),
            ])),
          ),
      ],
    );
  }
}
