import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';

void main() {
  const generic = 'Something went wrong. Try again.';

  test('PAY-02: every payment error code has its own copy', () {
    const codes = [
      ErrorCodes.notAuthenticated,
      ErrorCodes.rateLimited,
      ErrorCodes.invalidInput,
      ErrorCodes.invalidCoupon,
      ErrorCodes.alreadyEnrolled,
      ErrorCodes.courseNotFound,
      ErrorCodes.priceUnavailable,
      ErrorCodes.orderOpenExists,
      ErrorCodes.orderNotFound,
      ErrorCodes.orderNotOpen,
      ErrorCodes.orderExpired,
      ErrorCodes.proofMissing,
      ErrorCodes.proofTooLarge,
      ErrorCodes.invalidFileType,
      ErrorCodes.duplicateReference,
      ErrorCodes.network,
      ErrorCodes.internal,
    ];
    for (final code in codes) {
      expect(PaymentsCopy.errorBody(code), isNot(generic), reason: code);
    }
  });

  group('PAY-11 refundNote', () {
    const tail =
        'Your teacher sends the money back outside the platform, and your '
        'access to the course ends.';

    test('names the window in hours', () {
      expect(
        PaymentsCopy.refundNote(24),
        'Refunds are possible within 24 hours of approval. $tail',
      );
    });

    test('uses the singular for one hour', () {
      expect(
        PaymentsCopy.refundNote(1),
        'Refunds are possible within 1 hour of approval. $tail',
      );
    });

    test('has no number when the window is unknown', () {
      expect(
        PaymentsCopy.refundNote(null),
        'Refunds are possible for a short time after approval. $tail',
      );
    });
  });

  test('PAY-02: unknown codes never leak raw text', () {
    expect(PaymentsCopy.errorBody('PostgrestException: boom'), generic);
  });
}
