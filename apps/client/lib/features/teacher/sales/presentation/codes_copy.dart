import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';

/// User-facing copy of the Codes tab and the batch page (English only).
abstract final class CodesCopy {
  static const title = 'Activation codes';
  static const note =
      'A code gives one student full access to a course without a payment '
      'request.';
  static const generate = 'Generate codes';
  static const noLabel = 'No label';
  static const loadErrorTitle = "Couldn't load code batches";
  static const emptyTitle = 'No code batches yet';
  static const emptyBody = 'Generate codes to give students access.';

  static String redeemedOf(int redeemed, int total) =>
      '$redeemed of $total redeemed';

  static String batchLabel(CodeBatch batch) => batch.note ?? noLabel;

  // Generate dialog.
  static const generateTitle = 'Generate codes';
  static const courseLabel = 'Course';
  static const courseRequired = 'Choose a course.';
  static const draftSuffix = ' (draft)';
  static const draftNote =
      'Students can redeem these after you publish the course.';
  static const countLabel = 'Number of codes';
  static String countHint(int max) => 'Whole number from 1 to $max';
  static String countInvalid(int max) => 'Enter a whole number from 1 to $max.';
  static const labelLabel = 'Label';
  static const labelHint = 'Who are these for?';
  static const labelRequired = 'Enter a label.';
  static const labelMaxLength = 120;
  static const cancel = 'Cancel';
  static const coursesLoadError = "Couldn't load the courses.";
  static const retry = 'Try again';
  static const unconfirmed =
      "We couldn't confirm this. Check the list before you try again.";

  static String generateError(String code) => switch (code) {
    ErrorCodes.network || ErrorCodes.internal => unconfirmed,
    ErrorCodes.invalidInput => 'Check the course, number and label.',
    _ => PaymentsCopy.errorBody(code),
  };

  // Batch page.
  static const backToCodes = 'Back to codes';
  static const shareWarning =
      'Each code gives one student full access. Share it only with that '
      'student.';
  static const copyUnused = 'Copy unused codes';
  static String copied(int count) =>
      count == 1 ? 'Copied 1 code' : 'Copied $count codes';
  static const copyFailed =
      "Couldn't copy. Select the codes and copy them yourself.";
  static const notRedeemed = 'Not used yet';
  static const accountDeleted = 'Redeemed — account deleted';
  static const notFoundTitle = "This batch doesn't exist";
  static const notFoundBody = 'It may have been removed.';
  static const batchLoadErrorTitle = "Couldn't load this batch";

  static String redeemedBy(String who, String date) => '$who · $date';
}
