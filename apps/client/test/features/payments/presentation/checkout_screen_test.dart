import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

import '../payments_fixtures.dart';
import 'checkout_test_harness.dart';

const _ipa = InstapayReceiver(ipa: 'amr@instapay', receiverName: 'Amr Samy');
const _wallet = WalletReceiver(
  number: '01001234567',
  provider: 'Vodafone Cash',
  receiverName: 'Amr Samy',
);

CheckoutChoose _choose({
  CheckoutNotice? notice,
  AppError? error,
  bool submitting = false,
  int? refundWindowHours,
}) => CheckoutChoose(
  course: checkoutCourse,
  price: checkoutCourse.price!,
  notice: notice,
  refundWindowHours: refundWindowHours,
  actionError: error,
  isSubmitting: submitting,
);

CheckoutAwaitingPayment _awaiting({
  Receiver receiver = _ipa,
  ProofDraft draft = const ProofDraft(),
  AppError? error,
}) => CheckoutAwaitingPayment(
  order: checkoutOrder('awaiting_payment'),
  receiver: receiver,
  proofDraft: draft,
  actionError: error,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(registerCheckoutFallbacks);

  for (final width in [360.0, 1280.0]) {
    group('PAY-02: checkout at ${width.toInt()} px', () {
      testWidgets('loading shows the skeleton', (tester) async {
        await pumpCheckout(
          tester,
          checkoutCubit(const CheckoutLoading()),
          width: width,
        );
        expect(find.byType(AppSkeleton), findsOneWidget);
      });

      testWidgets('failed shows mapped copy and Retry reloads', (tester) async {
        final cubit = checkoutCubit(
          const CheckoutFailed(AppError(ErrorCodes.network)),
        );
        await pumpCheckout(tester, cubit, width: width);
        expect(find.byType(ErrorRetry), findsOneWidget);
        expect(
          find.text('Check your connection and try again.'),
          findsOneWidget,
        );
        await _tap(tester, find.text('Retry'));
        verify(() => cubit.load('sat-math')).called(1);
      });

      testWidgets('choose shows course, price and a notice', (tester) async {
        await pumpCheckout(
          tester,
          checkoutCubit(_choose(notice: CheckoutNotice.previousExpired)),
          width: width,
        );
        expect(find.text('SAT Math'), findsOneWidget);
        expect(find.text('EGP 1,500'), findsOneWidget);
        expect(find.text('InstaPay'), findsOneWidget);
        expect(find.text('Mobile wallet'), findsOneWidget);
        expect(
          find.text('Your last request expired. Start a new one to continue.'),
          findsOneWidget,
        );
      });

      testWidgets('PAY-11: choose states the refund window', (tester) async {
        await pumpCheckout(
          tester,
          checkoutCubit(_choose(refundWindowHours: 24)),
          width: width,
        );
        expect(
          find.text(
            'Refunds are possible within 24 hours of approval. Your teacher '
            'sends the money back outside the platform, and your access to '
            'the course ends.',
          ),
          findsOneWidget,
        );
      });

      testWidgets('PAY-11: choose without a window says a short time', (
        tester,
      ) async {
        await pumpCheckout(tester, checkoutCubit(_choose()), width: width);
        expect(
          find.text(
            'Refunds are possible for a short time after approval. Your '
            'teacher sends the money back outside the platform, and your '
            'access to the course ends.',
          ),
          findsOneWidget,
        );
      });

      testWidgets('choose asks for a test date before buying', (tester) async {
        final cubit = checkoutCubit(_choose());
        await pumpCheckout(tester, cubit, width: width);
        await _tap(tester, find.text('Buy'));
        expect(find.text('Pick your test date.'), findsOneWidget);
        verifyNever(
          () => cubit.createOrder(any(), any(), coupon: any(named: 'coupon')),
        );
      });

      testWidgets('choose sends method, date and coupon', (tester) async {
        final cubit = checkoutCubit(_choose());
        await pumpCheckout(tester, cubit, width: width);
        await _tap(tester, find.text('Mobile wallet'));
        await _tap(tester, find.widgetWithText(TextField, 'Test date'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).last,
          'SAVE10',
        );
        await _tap(tester, find.text('Buy'));
        verify(
          () => cubit.createOrder(
            PaymentMethod.wallet,
            DateTime(2026, 12, 9),
            coupon: 'SAVE10',
          ),
        ).called(1);
      });

      testWidgets('choose shows an action error inline', (tester) async {
        await pumpCheckout(
          tester,
          checkoutCubit(_choose(error: const AppError('invalid_coupon'))),
          width: width,
        );
        expect(find.text("That coupon code isn't valid."), findsOneWidget);
      });

      testWidgets('awaiting shows amount, receiver and deadline', (
        tester,
      ) async {
        await pumpCheckout(
          tester,
          checkoutCubit(_awaiting()),
          width: width,
        );
        expect(find.text('EGP 1,500'), findsOneWidget);
        expect(find.text('amr@instapay'), findsOneWidget);
        expect(find.text('Amr Samy'), findsOneWidget);
        expect(find.textContaining('Pay by'), findsOneWidget);
        expect(find.text('Send your proof of payment'), findsOneWidget);
      });

      testWidgets('awaiting wallet shows number and provider', (tester) async {
        await pumpCheckout(
          tester,
          checkoutCubit(_awaiting(receiver: _wallet)),
          width: width,
        );
        expect(find.text('01001234567'), findsOneWidget);
        expect(find.text('Vodafone Cash'), findsOneWidget);
      });

      testWidgets('copy puts the value on the clipboard', (tester) async {
        final copied = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied.add((call.arguments as Map)['text'] as String);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await pumpCheckout(
          tester,
          checkoutCubit(_awaiting()),
          width: width,
        );
        await _tap(tester, find.text('Copy').first);
        expect(copied, ['amr@instapay']);
        expect(find.text('Copied'), findsOneWidget);
      });

      testWidgets('unconfigured receiver warns and hides the proof form', (
        tester,
      ) async {
        await pumpCheckout(
          tester,
          checkoutCubit(
            _awaiting(
              receiver: const InstapayReceiver(ipa: '', receiverName: ''),
            ),
          ),
          width: width,
        );
        expect(
          find.text(
            "Transfer details aren't set up yet. Please check back soon.",
          ),
          findsOneWidget,
        );
        expect(find.byType(AppBanner), findsOneWidget);
        expect(find.text('Send your proof of payment'), findsNothing);
        expect(find.text('Cancel request'), findsOneWidget);
      });

      testWidgets('proof form shows the picked file and submits', (
        tester,
      ) async {
        final cubit = checkoutCubit(
          _awaiting(draft: ProofDraft(image())),
        );
        await pumpCheckout(tester, cubit, width: width);
        expect(find.text('proof.png (3 B)'), findsOneWidget);
        await tester.enterText(
          find.byType(TextField).first,
          'REF12345',
        );
        await tester.enterText(
          find.byType(TextField).last,
          '01000000000',
        );
        await _tap(tester, find.text('Send proof'));
        verify(() => cubit.submitProof('REF12345', '01000000000')).called(1);
      });

      testWidgets('proof form asks the cubit to pick an image', (tester) async {
        final cubit = checkoutCubit(_awaiting());
        await pumpCheckout(tester, cubit, width: width);
        await _tap(tester, find.text('Choose receipt image'));
        verify(cubit.pickProof).called(1);
      });

      testWidgets('proof action error shows mapped copy', (tester) async {
        await pumpCheckout(
          tester,
          checkoutCubit(_awaiting(error: const AppError('proof_too_large'))),
          width: width,
        );
        expect(
          find.text('That image is too large. Choose a smaller screenshot.'),
          findsOneWidget,
        );
      });

      testWidgets('cancel asks to confirm, then cancels', (tester) async {
        final cubit = checkoutCubit(_awaiting());
        await pumpCheckout(tester, cubit, width: width);
        await _tap(tester, find.text('Cancel request'));
        expect(find.text('Cancel this request?'), findsOneWidget);
        await tester.tap(find.text('Cancel request').last);
        await tester.pumpAndSettle();
        verify(cubit.cancelOrder).called(1);
      });

      testWidgets('keeping the request does not cancel', (tester) async {
        final cubit = checkoutCubit(_awaiting());
        await pumpCheckout(tester, cubit, width: width);
        await _tap(tester, find.text('Cancel request'));
        await tester.tap(find.text('Keep request'));
        await tester.pumpAndSettle();
        verifyNever(cubit.cancelOrder);
        expect(find.text('Cancel this request?'), findsNothing);
      });

      testWidgets('under review shows the card and refreshes', (tester) async {
        final cubit = checkoutCubit(
          CheckoutUnderReview(
            checkoutOrder('under_review'),
            actionError: const AppError(ErrorCodes.network),
          ),
        );
        await pumpCheckout(tester, cubit, width: width);
        expect(find.text('Your request is under review'), findsOneWidget);
        expect(
          find.text('Check your connection and try again.'),
          findsOneWidget,
        );
        await _tap(tester, find.text('Check status'));
        verify(cubit.refresh).called(1);
      });

      testWidgets('rejected shows the reason and the proof form', (
        tester,
      ) async {
        await pumpCheckout(
          tester,
          checkoutCubit(
            CheckoutRejected(
              order: checkoutOrder('rejected', rejectReason: 'Amount differs'),
            ),
          ),
          width: width,
        );
        expect(find.text("We couldn't confirm your payment"), findsOneWidget);
        expect(find.text('Amount differs'), findsOneWidget);
        expect(find.text('Send proof'), findsOneWidget);
      });

      testWidgets('enrolled offers Go to course', (tester) async {
        var opened = 0;
        await pumpCheckout(
          tester,
          checkoutCubit(const CheckoutEnrolled(checkoutCourse)),
          width: width,
          onOpenCourse: () => opened++,
        );
        expect(find.text("You're enrolled"), findsOneWidget);
        await _tap(tester, find.text('Go to course'));
        expect(opened, 1);
      });
    });
  }
}
