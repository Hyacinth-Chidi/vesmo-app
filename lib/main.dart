import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'state/providers.dart';
import 'ui/app.dart';
import 'ui/onboarding/onboarding_gate.dart';
import 'ui/router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  final session = container.read(sessionProvider.notifier);
  // The saved sign-in and the last copy of the screens are read while the
  // launch screen is still up, so the app opens as it was left (offline too)
  // without a flash of the signed-out home. Never more than 2 s.
  await session.restoreSaved().timeout(const Duration(seconds: 2), onTimeout: () {});
  session.restore().ignore();
  runApp(UncontrolledProviderScope(container: container, child: const VesmoApp()));
}

class VesmoApp extends ConsumerStatefulWidget {
  const VesmoApp({super.key});
  @override
  ConsumerState<VesmoApp> createState() => _VesmoAppState();
}

class _VesmoAppState extends ConsumerState<VesmoApp> {
  final _router = buildRouter();

  @override
  Widget build(BuildContext context) {
    return VesmoMaterialApp(
      router: _router,
      // First launch, signed out: onboarding once, above the router.
      builder: (context, child) => OnboardingGate(router: _router, child: child!),
    );
  }
}
