import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';

abstract final class ReviewCopy {
  static const title = 'Review';
  static const summaryTitle = 'Review complete';
  static const summaryHint =
      'The topic page shows when you can retake the quiz.';
  static const String backButton = LearningCopy.backToTopic;
  static const nothingLeft = 'Nothing left to review.';
  static const noQuestions = 'No review questions yet. Ask your teacher.';
  static const errorTitle = "Couldn't load your review";

  static String progressLabel(int rep, int total) => 'Question $rep of $total';

  static String summaryBody(int total) => total == 1
      ? 'You answered the review question.'
      : 'You answered all $total questions.';

  static String errorBody(String code) => code == ErrorCodes.network
      ? LearningCopy.networkBody
      : LearningCopy.genericBody;
}
