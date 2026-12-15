import 'package:flutter_test/flutter_test.dart';

import 'fake_api.dart';
import 'test_app.dart';

void main() {
  testWidgets('the app opens its connection on start, and again for sign-in', (t) async {
    final api = FakeVesmoApi()..services_ = sampleApps();
    final r = await pumpApp(t, testContainer(api));
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c == 'warmUp'), hasLength(1));
    r.push('/sign-in');
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c == 'warmUp'), hasLength(2), reason: 'typing a password can outlast an idle connection');
  });
}
