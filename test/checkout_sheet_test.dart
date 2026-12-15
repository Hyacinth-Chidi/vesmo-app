import 'package:flutter_test/flutter_test.dart';
import 'package:vesmo/ui/screens/checkout_sheet.dart';

void main() {
  final back = Uri.parse('https://api.vesmo.techfamz.com/v1/payments/korapay/return');
  CheckoutStep step(String u) => checkoutStep(Uri.parse(u), back);

  test('Korapay, card checks and bank pages stay in the sheet', () {
    expect(step('https://checkout.korapay.com/VSM1/pay'), CheckoutStep.stay);
    expect(step('https://3ds.somebank.com/acs?x=1'), CheckoutStep.stay);
    expect(step('about:blank'), CheckoutStep.stay);
  });

  test('reaching the return address finishes the checkout', () {
    expect(step('https://api.vesmo.techfamz.com/v1/payments/korapay/return?reference=VSM1'), CheckoutStep.finish);
    expect(step('https://api.vesmo.techfamz.com/v1/payments/korapay/return'), CheckoutStep.finish);
    expect(step('https://evil.example/v1/payments/korapay/return'), CheckoutStep.stay, reason: 'only our own address');
  });

  test('links for other apps open those apps', () {
    expect(step('intent://pay#Intent;scheme=bankapp;end'), CheckoutStep.outside);
    expect(step('tel:*737#'), CheckoutStep.outside);
    expect(step('mailto:help@korapay.com'), CheckoutStep.outside);
  });
}
