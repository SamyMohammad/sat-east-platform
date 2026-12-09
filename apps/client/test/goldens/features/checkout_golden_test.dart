@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';

import '../../features/payments/presentation/checkout_test_harness.dart';
import 'feature_golden_harness.dart';

void main() {
  setUpAll(registerCheckoutFallbacks);

  final states = <String, CheckoutState>{
    'choose': CheckoutChoose(
      course: checkoutCourse,
      price: checkoutCourse.price!,
    ),
    'awaiting': CheckoutAwaitingPayment(
      order: checkoutOrder('awaiting_payment'),
      receiver: const InstapayReceiver(
        ipa: 'amr@instapay',
        receiverName: 'Amr Samy',
      ),
    ),
    'under_review': CheckoutUnderReview(checkoutOrder('under_review')),
  };

  for (final entry in states.entries) {
    for (final width in [360.0, 1280.0]) {
      for (final brightness in Brightness.values) {
        final name =
            'checkout_${entry.key}_${brightness.name}_${width.toInt()}';
        testWidgets('PAY-02: golden $name', (tester) async {
          await expectFeatureGolden(
            tester,
            name: name,
            width: width,
            height: 1400,
            brightness: brightness,
            location: '/catalogue/sat-math/buy',
            child: checkoutView(checkoutCubit(entry.value)),
          );
        });
      }
    }
  }
}
