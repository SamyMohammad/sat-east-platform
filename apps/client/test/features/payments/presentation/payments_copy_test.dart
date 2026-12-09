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

  test('PAY-02: unknown codes never leak raw text', () {
    expect(PaymentsCopy.errorBody('PostgrestException: boom'), generic);
  });
}
