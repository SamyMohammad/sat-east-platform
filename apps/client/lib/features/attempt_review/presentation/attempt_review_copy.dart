import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/format_percentage.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';

abstract final class AttemptReviewCopy {
  static const title = 'Attempt report';

  /// Names the topic when the caller knew it.
  static String titleFor(String? topicTitle) =>
      topicTitle == null ? title : '$title \u00b7 $topicTitle';
  static const retry = 'Retry';
  static const back = 'Back';
  static const hidden = 'Pass the topic quiz to see keys and explanations.';
  static const empty = 'No questions to review.';
  static String question(int index) => 'Question ${index + 1}';
  static String score(int raw, int total, double pct) =>
      '$raw / $total \u00b7 ${formatPercentage(pct)}';

  /// One line under the score after a teacher fixed a key (GRD-04). Equal
  /// rounded percentages fall back to raw counts so it never reads
  /// "from 67% to 67%".
  static String regraded({
    required int fromRaw,
    required double fromPct,
    required int raw,
    required int total,
    required double pct,
  }) {
    final from = formatPercentage(fromPct);
    final to = formatPercentage(pct);
    final range = from == to
        ? 'from $fromRaw to $raw out of $total'
        : 'from $from to $to';
    return 'Your score went up $range after a question was corrected.';
  }

  static String errorBody(String code) => switch (code) {
    ErrorCodes.attemptNotSubmitted =>
      'Submit this attempt before viewing its report.',
    ErrorCodes.forbidden => 'This report is not available to your account.',
    ErrorCodes.network => LearningCopy.networkBody,
    _ => LearningCopy.genericBody,
  };
}
