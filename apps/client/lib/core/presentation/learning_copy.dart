abstract final class LearningCopy {
  static const backToTopic = 'Back to topic';
  static const openTopic = 'Open topic';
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

  /// "Pass mark 75%" on the quiz result.
  static String passMark(int mark) => 'Pass mark $mark%';
}
