abstract final class LearningCopy {
  static const backToTopic = 'Back to topic';
  static const lockedBody =
      'This topic is locked. Pass the previous quiz first.';
  static const lockedTitle = 'Not open yet';
  static String quizToOpen(String noun) =>
      "Pass the previous topic's quiz to open $noun.";
  static String videoToOpen(String noun) =>
      "Watch the topic's video to open $noun.";
  static String enrollToOpen(String noun) =>
      'Ask your teacher to enroll you in this course to open $noun.';
  static String accessToOpen(String noun) =>
      'Ask your teacher for access to open $noun.';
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

  /// "Pass mark 75%" (quiz result, skills trend).
  static String passMark(int mark) => 'Pass mark $mark%';
}
