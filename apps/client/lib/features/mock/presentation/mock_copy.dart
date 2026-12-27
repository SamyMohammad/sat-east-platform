import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/shared/widgets/grouped_review.dart';

/// English copy for the student mock exam screens.
abstract final class MockCopy {
  static const hubTitle = 'Mock exams';
  static const hubIntro =
      'Full-length SAT Math practice exams, timed in two modules.';
  static const noCourseTitle = 'Mock exams are available with a SAT enrolment';
  static const noCourseMessage =
      'Enrol in the SAT course to unlock your mock exams.';
  static const noFormsTitle = 'No mock exams yet';
  static const noFormsMessage = 'Your teacher has not published one yet.';

  static const start = 'Start';
  static const resume = 'Resume';
  static const finished = 'Finished';
  static const available = 'Available';
  static const inProgress = 'In progress';
  static const locked = 'Locked';
  static const retry = 'Retry';

  static String formTitle(int k) => 'Mock exam $k';
  static String finishFirst(int k) => 'Finish ${formTitle(k)} first';

  static String unlockHint(int need, int passed) => need == 1
      ? 'Pass 1 topic to unlock. You have passed $passed.'
      : 'Pass $need topics to unlock. You have passed $passed.';

  static const preExamTitle = 'Before you start';
  static const preExamIntro = 'This mock follows the real test format.';
  static const noCalculatorRule =
      'There is no built-in calculator yet. Have your own ready, or open one '
      'in another window; your exam stays open.';
  static const List<String> preExamRules = [
    'Two modules, 22 questions and 35 minutes each.',
    'The timer does not pause, even if you leave the page.',
    'Once you submit a module you cannot go back to it.',
    'There is a short break between the modules.',
    'Your second module depends on how you do in the first.',
    'You will see an estimated score range at the end.',
    noCalculatorRule,
    'A reference sheet with the formulas is in the exam bar.',
  ];
  static const shortcutsHeading = 'Keyboard shortcuts';
  static const closeReferenceShortcut = 'Esc: Close the reference sheet';
  static const phoneBanner =
      'A laptop or tablet works best for a full-length mock exam.';
  static const startModule1 = 'Start module 1';

  // Exam.
  static const String leaveButton = LearningCopy.leave;
  static const leaveTitle = 'Leave the exam?';
  static const String keepGoing = LearningCopy.keepGoing;
  static const reference = 'Reference';
  static const referenceTitle = 'Reference sheet';
  static const close = 'Close';
  static const submitModule = 'Submit module';
  static const backToQuestions = 'Back to questions';
  static const notSaved = 'Not saved — retrying';
  static const saveStopped = 'Not saved — the module is no longer open';
  static const submitting = 'Submitting module…';
  static const submitError = "Couldn't submit this module. Try again.";
  static const retrySubmit = 'Retry submit';
  static const backToHub = 'Back to mock exams';
  static String reportTitle(int? k) =>
      k == null ? 'Mock exam report' : '${formTitle(k)} report';
  static String inModule(int n, String line) => 'In module $n: $line';
  static const reportLoading = 'Loading your report';
  static const viewReport = 'View report';
  static const estimatedScore = 'Estimated score';
  static const rangeUnavailable =
      'A score range is not available for this mock yet.';
  static const estimateNote =
      'Estimate — official SAT scoring uses a different, unpublished model.';
  static const domainHeading = 'Results by domain';
  static const resultLoading = 'Loading your results';
  static const gapBody =
      'Take a short break. Module 2 starts when the timer reaches zero.';
  static const gapCountdown = 'Module 2 starts in';
  static const gapStart = 'Start module 2 now';
  static const reviewIntro =
      'Select a question to go back to it. You cannot return to this module '
      'after you submit.';

  static String moduleCorrect(int n, int correct) =>
      'Module $n: $correct correct';
  static String scoreRange(int low, int high) => '$low–$high';

  /// Server route values: `M2H` (harder module 2) and `M2E` (easier).
  static String routeLabel(String route) => switch (route) {
    'M2H' => 'Module 2 was the harder set, based on your Module 1 result.',
    'M2E' => 'Module 2 was the easier set, based on your Module 1 result.',
    _ => 'Module 2 was chosen from your Module 1 result.',
  };

  static String missedHeading(int n) => GroupedReviewCopy.missed(n);
  static String correctHeading(int n) => GroupedReviewCopy.correct(n);
  static String reportQuestion(int moduleNo, int number) =>
      'Module $moduleNo \u00b7 Question $number';
  static String question(int index) => 'Question ${index + 1}';
  static String submitModuleN(int n) => 'Submit module $n';
  static String reviewTitle(int n) => 'Review module $n';
  static String gapTitle(int n) => 'Module $n submitted';
  static String answeredOf(int answered, int total) =>
      '$answered of $total answered';
  static String confirmBody(int unanswered) => unanswered == 0
      ? 'All questions are answered. After you submit you cannot come back '
            'to this module.'
      : unanswered == 1
      ? '1 question is unanswered. After you submit you cannot come back '
            'to this module.'
      : '$unanswered questions are unanswered. After you submit you cannot '
            'come back to this module.';

  static String errorTitle(String code) => switch (code) {
    ErrorCodes.mockLocked => 'Mock exam locked',
    ErrorCodes.mockNoneAvailable => 'No mock exam available',
    ErrorCodes.notEnrolled => LearningCopy.notEnrolledTitle,
    ErrorCodes.accessExpired => LearningCopy.expiredTitle,
    ErrorCodes.rateLimited => 'Too many tries',
    _ => 'Something went wrong',
  };

  static String errorBody(String code) => switch (code) {
    ErrorCodes.mockLocked =>
      'Pass more topic quizzes to unlock the next mock exam.',
    ErrorCodes.mockNoneAvailable =>
      "You've taken every mock exam that is available right now.",
    ErrorCodes.notEnrolled => LearningCopy.notEnrolledBody,
    ErrorCodes.accessExpired => LearningCopy.expiredBody,
    ErrorCodes.rateLimited => 'Wait a moment, then try again.',
    ErrorCodes.network => LearningCopy.networkBody,
    _ => LearningCopy.genericBody,
  };
}
