import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/payment_limits.dart';

/// English copy for the checkout screen. Error bodies map codes only; raw
/// exception text is never shown.
abstract final class PaymentsCopy {
  static const loadErrorTitle = "Couldn't load checkout";

  // Choose
  static const chooseTitle = 'Buy this course';
  static const methodLabel = 'How will you pay?';
  static const dateLabel = 'Test date';
  static const dateMissing = 'Pick your test date.';
  static const couponLabel = 'Coupon code (optional)';
  static const buy = 'Buy';
  static const _refundTail =
      'Your teacher sends the money back outside the platform, and your '
      'access to the course ends.';

  /// The refund policy under Buy (PAY-11). [hours] is the server window; null
  /// when it could not be read, so no number is hardcoded here.
  static String refundNote(int? hours) => hours == null
      ? 'Refunds are possible for a short time after approval. $_refundTail'
      : 'Refunds are possible within ${hours == 1 ? '1 hour' : '$hours hours'} '
            'of approval. $_refundTail';
  static const noticeExpired =
      'Your last request expired. Start a new one to continue.';
  static const noticeCancelled = 'You cancelled your last request.';

  // Transfer
  static const transferTitle = 'Send your payment';
  static const amountLabel = 'Amount to send';
  static const ipaLabel = 'InstaPay address (IPA)';
  static const walletLabel = 'Wallet number';
  static const providerLabel = 'Wallet provider';
  static const receiverLabel = 'Receiver name';
  static const copy = 'Copy';
  static const copied = 'Copied';
  static const notConfigured =
      "Transfer details aren't set up yet. Please check back soon.";
  static const cancelRequest = 'Cancel request';
  static const cancelTitle = 'Cancel this request?';
  static const cancelBody =
      'You can start a new request and change the payment method or coupon.';
  static const keepRequest = 'Keep request';

  // Proof
  static const proofTitle = 'Send your proof of payment';
  static const referenceLabel = 'Transaction reference';
  static const referenceHint =
      '${PaymentLimits.referenceMin} to ${PaymentLimits.referenceMax} '
      'characters';
  static const senderLabel = 'Sender phone or account';
  static const senderHint =
      '${PaymentLimits.senderMin} to ${PaymentLimits.senderMax} characters';
  static const pickImage = 'Choose receipt image';
  static const changeImage = 'Change image';
  static const noImage = 'JPEG, PNG or WebP screenshot of your receipt';
  static const submitProof = 'Send proof';

  // Status cards
  static const underReviewTitle = 'Your request is under review';
  static const underReviewBody =
      "We're checking your payment. You'll get access as soon as it's "
      'approved.';
  static const refresh = 'Check status';
  static const rejectedTitle = "We couldn't confirm your payment";
  static const rejectedBody = 'Send a new proof of payment for this request.';
  static const enrolledTitle = "You're enrolled";
  static const enrolledBody = 'Your payment is confirmed. Enjoy the course.';
  static const goToCourse = 'Go to course';

  // Order history
  static const ordersTitle = 'My orders';
  static const ordersLoadErrorTitle = "Couldn't load your orders";
  static const ordersEmptyTitle = 'No orders yet';
  static const ordersEmptyBody =
      'When you buy a course, your orders show up here.';

  static String orderStatusLabel(OrderStatus status) => switch (status) {
    OrderStatus.awaitingPayment => 'Awaiting payment',
    OrderStatus.underReview => 'Under review',
    OrderStatus.approved => 'Approved',
    OrderStatus.rejected => 'Rejected',
    OrderStatus.expired => 'Expired',
    OrderStatus.refunded => 'Refunded',
    OrderStatus.cancelled => 'Cancelled',
  };

  static String orderRequested(String date) => 'Requested $date';
  static String orderDecided(String date) => 'Decided $date';
  static String orderRejectReason(String reason) => 'Reason: $reason';

  static String methodName(PaymentMethod method) => switch (method) {
    PaymentMethod.instapay => 'InstaPay',
    PaymentMethod.wallet => 'Mobile wallet',
  };

  static String payBy(String when) => 'Pay by $when';

  static String errorBody(String code) => switch (code) {
    ErrorCodes.notAuthenticated => 'Your session has ended. Sign in again.',
    ErrorCodes.rateLimited =>
      'Too many tries. Wait a few minutes and try '
          'again.',
    ErrorCodes.invalidInput => 'Check the details you entered and try again.',
    ErrorCodes.invalidCoupon => "That coupon code isn't valid.",
    ErrorCodes.alreadyEnrolled => "You're already enrolled in this course.",
    ErrorCodes.courseNotFound => "This course isn't available.",
    ErrorCodes.priceUnavailable =>
      "This course can't be bought right now. Try again later.",
    ErrorCodes.orderOpenExists =>
      'You already have an open request for this course.',
    ErrorCodes.orderNotFound ||
    ErrorCodes.orderNotOpen => 'This request can no longer be changed.',
    ErrorCodes.orderExpired => 'This request expired. Start a new one.',
    ErrorCodes.deletionScheduled =>
      'Your account is set to be deleted. Cancel the deletion in My account '
          'to continue.',
    ErrorCodes.proofMissing => 'Add a screenshot of your receipt first.',
    ErrorCodes.proofTooLarge =>
      'That image is too large. Choose a smaller screenshot.',
    ErrorCodes.invalidFileType => 'Use a JPEG, PNG or WebP image.',
    ErrorCodes.duplicateReference =>
      'That transaction reference was already used. Check it and try again.',
    ErrorCodes.unsupported => "This browser can't choose files.",
    ErrorCodes.network => 'Check your connection and try again.',
    ErrorCodes.internal => 'Something went wrong on our side. Try again.',
    _ => 'Something went wrong. Try again.',
  };
}
