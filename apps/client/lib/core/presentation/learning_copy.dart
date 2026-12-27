abstract final class LearningCopy {
  static const backToTopic = 'Back to topic';
  static const openTopic = 'Open topic';
  static const lockedBody =
      'This topic is locked. Pass the previous quiz first.';
  static const notEnrolledTitle = 'No course yet';
  static const notEnrolledBody = "You're not enrolled in a course yet.";

  /// Title of the no-course card an access-app (Android, iOS, Windows)
  /// student sees. With it: [noCourseBody], "Check again", "Sign out", and
  /// where allowed the free topic and the teacher's contact. None of the
  /// access-app wording here may mention price, purchase or activation
  /// (store policy, ADR-006).
  static const accessAppNoCourses = 'No active courses on this account';
  static String noCourseBody(String? email) => [
    if (email != null) "You're signed in as $email.",
    'If you use another email for your course, sign out and use that one.',
    'If not, ask your teacher to open your course.',
  ].join(' ');
  static const checkAgain = 'Check again';
  static const signOut = 'Sign out';
  static const contactTeacher = 'Contact your teacher';
  static const tryFreeTopic = 'Try the free topic';
  static const signInForFreeTopic = 'Sign in to try the free topic';

  /// Access app only: sign-in subtitle and the extra sign-up line.
  static const accessAppSignInSubtitle =
      'Use the same account as on the website.';
  static const accessAppSignUpNote =
      'Your teacher opens your course after you create an account.';
  static const notAvailable = 'Not available on this account';
  static const expiredTitle = 'Access ended';
  static const expiredBody =
      'Your access has ended. Your progress is saved. Contact your teacher.';

  /// Web build only: the expired student can buy again or activate a code.
  static const expiredBuyBody =
      'Your access has ended. Buy the course again or enter an activation '
      'code.';
  static const networkBody = 'Check your connection and try again.';
  static const genericBody = 'Something went wrong. Try again.';

  /// "Pass mark 75%" on the quiz result.
  static String passMark(int mark) => 'Pass mark $mark%';
}
