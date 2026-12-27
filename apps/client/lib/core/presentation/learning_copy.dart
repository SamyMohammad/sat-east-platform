import 'package:sat_east_client/core/attempts/late_answers.dart';

abstract final class LearningCopy {
  static const backToTopic = 'Back to topic';
  static const lockedBody =
      'This topic is locked. Pass the previous quiz first.';
  static const notEnrolledTitle = 'No course yet';
  static const notEnrolledBody = "You're not enrolled in a course yet.";

  /// The only message an access-app (Android/iOS) student sees when there is
  /// no active course: no button, no link, no mention of how to get one.
  static const accessAppNoCourses = 'No active courses on this account';
  static const notAvailable = 'Not available on this account';
  static const expiredTitle = 'Access ended';
  static const expiredBody = 'Your access has ended. Contact your teacher.';

  /// Web build only: the expired student can buy again or activate a code.
  static const expiredBuyBody =
      'Your access has ended. Buy the course again or enter an activation '
      'code.';
  static const networkBody = 'Check your connection and try again.';
  static const genericBody = 'Something went wrong. Try again.';

  // Leaving timed work.
  static const keepGoing = 'Keep going';
  static const leave = 'Leave';
  static const leaveSavedBody =
      'Your answers are saved. The clock keeps running.';
  static const leaveUnsavedBody =
      'Some answers are not saved yet. The clock keeps running.';

  /// How many answers the server never confirmed; null when it confirmed all.
  /// It claims no cause: a stored answer whose reply was lost also counts.
  static String? lateAnswers(LateAnswers counts) {
    if (counts.isEmpty) return null;
    final n = counts.notArrived + counts.outdated;
    final answers = n == 1 ? 'answer' : 'answers';
    return 'We could not confirm $n $answers before time ran out.';
  }

  /// "Pass mark 75%" (quiz result, skills trend).
  static String passMark(int mark) => 'Pass mark $mark%';
}
