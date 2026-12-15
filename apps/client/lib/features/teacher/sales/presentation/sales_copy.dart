import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';

/// User-facing copy of the teacher Sales area (English only).
abstract final class SalesCopy {
  static const navLabel = 'Sales';
  static const title = 'Sales';
  static const assistantArea = 'Assistant';
  static const tabRequests = 'Requests';
  static const tabCoupons = 'Coupons';
  static const tabCodes = 'Codes';
  static const tabPrices = 'Prices';
  static const tabAssistants = 'Assistants';
  static const pendingBadgeLabel = 'requests waiting for review';

  // Requests list.
  static const filterAll = 'All';
  static const filterLabel = 'Filter requests by status';
  static const loadErrorTitle = "Couldn't load requests";
  static const emptyTitle = 'No requests here';
  static const emptyBody = 'Nothing matches this filter right now.';
  static const previousPage = 'Previous page';
  static const nextPage = 'Next page';
  static const selectPrompt = 'Select a request to review it.';
  static const notListedTitle = "This request isn't in the list";
  static const notListedBody =
      'It may have been decided, or it is on another page.';
  static const backToRequests = 'Back to requests';

  static String pageRange(int start, int end, int total) =>
      total == 0 ? '0 of 0' : '$start\u2013$end of $total';

  // Detail.
  static const detailTitle = 'Request details';
  static const fieldStudent = 'Student';
  static const fieldCourse = 'Course';
  static const fieldAmount = 'Amount';
  static const fieldMethod = 'Payment method';
  static const fieldTestDate = 'Target test date';
  static const fieldRequested = 'Requested';
  static const fieldStatus = 'Status';
  static const fieldDecided = 'Decided';
  static const fieldRejectReason = 'Reason given';
  static const proofTitle = 'Proof of payment';
  static const noProof = 'No proof yet';
  static const fieldReference = 'Transaction reference';
  static const fieldSender = 'Sender';
  static const fieldSubmitted = 'Submitted';
  static const screenshotSemantics = 'Payment screenshot, open full size';
  static const screenshotLoading = 'Loading screenshot';
  static const screenshotMissing = 'Screenshot no longer available';
  static const screenshotError = "Couldn't load the screenshot";
  static const screenshotUnreadable = "This image can't be displayed";
  static const screenshotRetry = 'Try again';
  static const screenshotClose = 'Close screenshot';
  static const fraudWarning =
      'Approve only after you see the transfer in your bank or wallet app '
      '\u2014 screenshots are easy to fake.';

  // Decisions.
  static const approve = 'Approve';
  static const reject = 'Reject';
  static const cancel = 'Cancel';
  static const approveTitle = 'Approve this request?';
  static String approveBody(String student, String course) =>
      '$student gets access to $course.';
  static const rejectTitle = 'Reject this request';
  static const reasonLabel = 'Reason for the student';
  static const reasonHint = 'Tell the student what to fix.';
  static const reasonRequired = 'Enter a reason.';
  static const reasonMaxLength = 500;
  static const approved = 'Request approved';
  static const rejected = 'Request rejected';

  // Refunds (PAY-11).
  static const refund = 'Refund';
  static const refundTitle = 'Refund this order?';
  static String refundBody(String student, String course) =>
      'Send $student their money back yourself, outside the platform '
      '(InstaPay or wallet). Their access to $course is removed as soon as '
      'you confirm.';
  static const refunded = 'Order refunded';

  static String decisionError(String code) => switch (code) {
    ErrorCodes.invalidState => 'This request was already decided',
    ErrorCodes.refundWindowClosed => 'The refund window has closed',
    ErrorCodes.forbidden => "You can't decide your own order",
    ErrorCodes.alreadyEnrolled =>
      'This student already has active access to the course',
    ErrorCodes.invalidInput => 'Check the reason and try again',
    _ => PaymentsCopy.errorBody(code),
  };

  // Prices (ADM-05).
  static const pricesTitle = 'Course prices';
  static const pricesNote = 'Existing requests keep their price.';
  static const pricesLoadErrorTitle = "Couldn't load prices";
  static const pricesEmptyTitle = 'No courses yet';
  static const pricesEmptyBody = 'Courses you create appear here.';
  static const noPrice = 'No price set';
  static const draftChip = 'Draft';
  static const priceFieldLabel = 'New price';
  static const priceCurrency = 'EGP';
  static const priceFieldHint = 'Whole pounds';
  static const savePrice = 'Save price';
  static const priceSaved = 'Price saved';

  static String priceError(String code) => switch (code) {
    ErrorCodes.invalidInput => 'Enter a whole number of pounds above 0.',
    _ => PaymentsCopy.errorBody(code),
  };

  // Transfer details (ADM-05).
  static const transferTitle = 'Transfer details';
  static const transferNote =
      'Students see these on the checkout screen when they pay.';
  static const transferLoadErrorTitle = "Couldn't load transfer details";
  static const instapayHeading = 'InstaPay';
  static const ipaLabel = 'IPA address';
  static const receiverNameLabel = 'Receiver name';
  static const walletHeading = 'Wallet';
  static const walletNumberLabel = 'Wallet number';
  static const walletProviderLabel = 'Provider';
  static const discard = 'Discard';
  static const saveDetails = 'Save details';
  static const transferSaved = 'Transfer details saved';
  static const transferFieldMaxLength = 100;

  static String transferError(String code) => switch (code) {
    ErrorCodes.invalidInput => 'Each value can be up to 100 characters.',
    _ => PaymentsCopy.errorBody(code),
  };

  // Assistants (ADM-08).
  static const assistantsExplain =
      'Assistants can review payment requests only \u2014 no prices, codes, '
      'coupons, refunds or content.';
  static const assistantsLoadErrorTitle = "Couldn't load assistants";
  static const assistantsEmptyTitle = 'No assistants yet';
  static const assistantsEmptyBody =
      'Add the email of an existing account to let them review requests.';
  static const assistantEmailLabel = 'Assistant email';
  static const addAssistant = 'Add assistant';
  static const assistantAdded = 'Assistant added';
  static const assistantRemoved = 'Assistant removed';
  static const removeAssistant = 'Remove';
  static const removeAssistantTitle = 'Remove this assistant?';
  static String removeAssistantBody(String who) =>
      '$who will lose access to payment requests and become a regular '
      'student.';
  static String assistantSince(String date) => 'Since $date';

  static String addAssistantError(String code) => switch (code) {
    ErrorCodes.invalidInput => 'Enter a valid email address.',
    ErrorCodes.studentNotFound => 'No account with that email',
    ErrorCodes.forbidden => "That account can't be an assistant",
    _ => PaymentsCopy.errorBody(code),
  };
}
