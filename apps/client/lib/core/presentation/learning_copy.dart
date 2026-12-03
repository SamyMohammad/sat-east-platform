abstract final class LearningCopy {
  static const backToTopic = 'Back to topic';
  static const lockedBody =
      'This topic is locked. Pass the previous quiz first.';
  static const notEnrolledTitle = 'No course yet';
  static const notEnrolledBody = "You're not enrolled in a course yet.";
  static const expiredTitle = 'Access ended';
  static const expiredBody = 'Your access has ended. Contact your teacher.';
  static const networkBody = 'Check your connection and try again.';
  static const genericBody = 'Something went wrong. Try again.';

  /// "Pass mark 75%" (quiz result, skills trend).
  static String passMark(int mark) => 'Pass mark $mark%';
}
