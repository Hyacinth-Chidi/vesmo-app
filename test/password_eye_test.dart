import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vesmo/ui/widgets/form_bits.dart';

void main() {
  Future<void> pumpField(WidgetTester tester, {required bool obscure}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: LabeledField(label: 'Password', controller: TextEditingController(), obscure: obscure)),
    ));
  }

  bool hidden(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField)).obscureText;

  testWidgets('passwordFieldEyeShowsAndHides', (tester) async {
    await pumpField(tester, obscure: true);
    await tester.enterText(find.byType(TextField), 'secret-pass');
    expect(hidden(tester), isTrue);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(hidden(tester), isFalse);
    expect(find.text('secret-pass'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(hidden(tester), isTrue);
  });

  testWidgets('plainFieldHasNoEye', (tester) async {
    await pumpField(tester, obscure: false);
    expect(find.byTooltip('Show password'), findsNothing);
  });
}
