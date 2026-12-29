import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';

abstract final class HomeCopy {
  static String continueStep(String name) => 'Continue ${name.toLowerCase()}';
  static const String openTopic = LearningCopy.openTopic;
  static const openContents = 'Open contents';
  static const activate = 'Enter activation code';
  static const browseCourses = 'Browse courses';
  static const expired = 'Your access has ended. Your progress is saved.';
  static const notEnrolled = "You're not in a course yet";
  static const errorTitle = "Couldn't load your home";
  static const mockRunning =
      'Your mock exam is still in progress. Its clock keeps running.';
  static const resumeMock = 'Resume';
  static const video = 'Video';
  static const notes = 'Notes';
  static const practice = 'Practice';
  static const homework = 'Homework';
  static const quiz = 'Quiz';
  static const watchVideo = 'Watch the lesson video';
  static const readNotes = 'Read the notes';
  static const takeQuiz = 'Take the quiz';
  static const finishQuiz = 'Finish your quiz';
  static const homeworkStart = 'Start your homework';

  static String greeting(String name, {bool firstRun = false}) {
    final prefix = firstRun ? 'Welcome' : 'Hi';
    return name.isEmpty ? prefix : '$prefix, $name';
  }

  static const noValue = '\u2014';
  static const List<String> stepNames = [
    video,
    notes,
    practice,
    homework,
    quiz,
  ];

  /// "SAT Math \u00b7 Algebra \u00b7 Topic 1.2", under the topic title.
  static String context(String course, String unit, String sortLabel) => [
    course,
    if (unit.isNotEmpty) unit,
    if (sortLabel.isNotEmpty) 'Topic $sortLabel',
  ].join(' \u00b7 ');

  /// "this week", or "in the last 14 days" when the window is not a week.
  static String period(int windowDays) => windowDays <= 0 || windowDays == 7
      ? 'this week'
      : 'in the last $windowDays days';
  static String answered(int windowDays) => 'Answered ${period(windowDays)}';
  static String accuracy(int windowDays) => 'Accuracy ${period(windowDays)}';
  static String noAnswers(int windowDays) =>
      'No answers yet ${period(windowDays)}';
  static String focusTitle(String skill) => '$skill costs you most';
  static String focusBody(int missed, int attempts) =>
      '$missed missed of $attempts answers. Practise it.';
  static String progressTail(int total) => 'of $total topics passed';
  static String nextUnlock(String next, String current) =>
      'Next unlock: $next, after the $current quiz.';
  static String step(int index, int total, String name) =>
      'Step $index of $total \u00b7 $name';
  static String startTopic(String sortLabel) => 'Start topic $sortLabel';
  static String practiceCount(int count, int min) =>
      '$count of $min practice questions';
  static String homeworkProgress(int answered, int total) =>
      '$answered answered, ${total - answered} to go';
  static String quizCooldown(String time) => 'Quiz opens again at $time';
  static String progress(int passed, int total) =>
      '$passed of $total topics passed';
  static String expiry(String course, int days, String date) =>
      'Your $course access ends in $days '
      '${days == 1 ? 'day' : 'days'}, on $date.';
  static String finished(String course) => 'You finished $course';
  static String errorBody(String code) => code == ErrorCodes.network
      ? LearningCopy.networkBody
      : LearningCopy.genericBody;

  /// The hero meta line for [step]: a bold lead and the rest of the sentence.
  static ({String lead, String rest}) stepMeta(
    CurrentStep step, {
    String cooldownTime = '',
  }) => switch (step) {
    VideoStep(:final video) when video.pct > 0 => (
      lead: '${video.pct}%',
      rest: ' of the lesson video watched.',
    ),
    VideoStep() => (lead: 'Lesson video', rest: ' is ready to watch.'),
    NotesStep() => (lead: 'Notes', rest: ' are ready to read.'),
    PracticeStep(:final count, :final min) => (
      lead: '$count of $min',
      rest:
          ' practice questions done. ${min - count} more '
          '${min - count == 1 ? 'opens' : 'open'} the homework.',
    ),
    HomeworkStep(:final homework) => switch ((
      homework.state,
      homework.total,
    )) {
      (HomeworkState.inProgress, final int total) => (
        lead: '${homework.answered} of $total',
        rest: ' homework questions answered.',
      ),
      _ => (lead: 'Homework', rest: ' is ready to start.'),
    },
    QuizStep(:final quiz) => switch (quiz) {
      QuizAvailable() => (
        lead: 'Quiz',
        rest: ' is open. Pass it to unlock the next topic.',
      ),
      QuizInProgress() => (
        lead: 'Quiz',
        rest: ' in progress. Finish it to pass this topic.',
      ),
      QuizCooldown() => (
        lead: 'Quiz',
        rest: ' opens again at $cooldownTime.',
      ),
      QuizPracticeNeeded(:final count, :final min) => (
        lead: '$count of $min',
        rest: ' practice questions done. Finish them to open the quiz.',
      ),
      QuizHomeworkNeeded() => (
        lead: 'Homework',
        rest: ' comes first. Finish it to open the quiz.',
      ),
      QuizReviewNeeded() => (
        lead: 'Review',
        rest: ' your missed skills before retaking the quiz.',
      ),
    },
  };
}
