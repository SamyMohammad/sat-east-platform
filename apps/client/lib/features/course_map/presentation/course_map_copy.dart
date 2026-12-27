import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';

/// User-facing English copy for the course map (CLAUDE.md B.5: never show
/// raw exception text).
abstract final class CourseMapCopy {
  static const headSubtitle =
      'Learn, practise, pass the quiz. Each pass opens the next topic.';
  static const String openTopic = LearningCopy.openTopic;
  static String continueTopic(String number, String title) =>
      'Continue: $number $title';
  static const previewBanner =
      "You're previewing this course. "
      'Enter an activation code to unlock every topic.';
  static const staffBanner =
      'Staff preview: you see this course as a student does. '
      'Every topic is open and nothing you do is saved.';
  static const backToTeacher = 'Back to teacher area';
  static const draftChip = 'Draft';
  static const String notAvailable = LearningCopy.notAvailable;
  static const activationNeeded = 'Activation needed';
  static const enterActivationCode = 'Enter activation code';
  static const freeChip = 'Free';
  static const statusPassed = 'Passed';
  static const statusInProgress = 'In progress';
  static const statusOpen = 'Open';
  static const statusLocked = 'Locked';
  static const emptyTitle = 'No topics yet';
  static const emptyBody = 'This course has no topics yet.';
  static const String notEnrolledTitle = LearningCopy.notEnrolledTitle;
  static const String notEnrolledBody = LearningCopy.notEnrolledBody;
  static const String expiredTitle = LearningCopy.expiredTitle;
  static const String expiredBody = LearningCopy.expiredBody;
  static const String expiredBuyBody = LearningCopy.expiredBuyBody;
  static const browseCourses = 'Browse courses';
  static const errorTitle = "Couldn't load your course";
  static const String networkBody = LearningCopy.networkBody;
  static const String genericBody = LearningCopy.genericBody;

  static const videoStep = 'Lesson video';
  static const notesStep = 'Notes';
  static const homeworkStep = 'Homework';
  static const quizStep = 'Quiz';

  static String progress(int passed, int total) =>
      '$passed of $total topics passed';

  static String headCount(int passed, int total) => '$passed/$total';

  static String passed(int? bestScorePct) => bestScorePct == null
      ? statusPassed
      : '$statusPassed \u00b7 $bestScorePct%';

  static String inProgress(CurrentStep? step) => step == null
      ? statusInProgress
      : '$statusInProgress \u00b7 step ${step.index} of ${CurrentStep.total}';

  static String stepLine(CurrentStep step) => switch (step) {
    VideoStep() => videoStep,
    NotesStep() => notesStep,
    PracticeStep(:final count, :final min) =>
      'Practice \u00b7 $count of $min done',
    HomeworkStep() => homeworkStep,
    QuizStep() => quizStep,
  };

  static String lockLine(String afterTitle) =>
      'Pass the $afterTitle quiz to open';

  static String errorBody(String code) =>
      code == ErrorCodes.network ? networkBody : genericBody;
}
