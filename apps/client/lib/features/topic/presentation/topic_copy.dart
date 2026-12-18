import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/format_percentage.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';

abstract final class TopicCopy {
  static const title = 'Topic';
  static const video = 'Video';
  static const notes = 'Notes';
  static const watchVideoFirst = 'Watch the video first.';
  static const openNotesFirst = 'Open the notes first.';

  static String videoProgress(int durationS, int pct, String? subtopicTitle) =>
      [
        ?subtopicTitle,
        '${durationS ~/ 60}:${(durationS % 60).toString().padLeft(2, '0')}',
        '$pct%',
      ].join(' \u00b7 ');
  static const staffOnlyStudents =
      'Practice, homework and the quiz are for students. '
      'Check their questions in the Question bank.';
  static const practice = 'Practice';
  static const quiz = 'Quiz';
  static const homeworkNeeded = 'Submit the homework first.';
  static const reviewNeeded =
      'Review your missed skills before retaking the quiz.';
  static const startQuiz = 'Start quiz';
  static const resumeQuiz = 'Resume quiz';
  static const passed = 'Passed';
  static const backButton = 'Back to course';
  static const errorTitle = "Couldn't load topic";

  static String practiceProgress(int count, int min) => count >= min
      ? 'Practice complete \u00b7 $count questions answered'
      : '$count of $min practice questions done';

  static String eyebrow(String sortLabel) => 'Topic $sortLabel';
  static String stepsDone(int done, int total) => '$done of $total steps done';
  static const nextStep = 'Next step';
  static const stepDone = 'Done';
  static const stepCurrent = 'Up next';
  static const stepLocked = 'Locked';
  static const homework = 'Homework';
  static const watchVideo = 'Watch video';
  static const resumeVideo = 'Resume video';
  static const openNotes = 'Open notes';
  static const practiceBody = 'Untimed, with feedback after every answer.';
  static const quizTitle = 'Take the topic quiz';
  static const quizBody = 'Timed and scored. Pass it to unlock the next topic.';
  static const topicComplete = 'Topic complete';
  static const topicCompleteTitle = 'You passed this topic';
  static const topicCompleteBody =
      'Every step stays open, so come back to review any time.';
  static String practiceTitle(int remaining) => remaining == 1
      ? 'Answer 1 more practice question'
      : 'Answer $remaining more practice questions';
  static const videoTitle = 'Watch the lesson';
  static String videoBody(
    int count,
    int totalS, {
    bool notesNext = false,
  }) {
    final minutes = (totalS / 60).ceil();
    final lessons = count == 1 ? '1 video' : '$count videos';
    final opens = notesNext ? 'The notes open' : 'Practice opens';
    final them = count == 1 ? 'it' : 'them';
    return '$lessons \u00b7 about $minutes min. '
        '$opens once you have watched $them.';
  }

  static const notesTitle = 'Read the notes';
  static const notesBody = 'Opening the notes unlocks practice.';

  static String practiceNeeded(int remaining) =>
      'Answer $remaining more practice questions to unlock the quiz.';

  static String cooldown(String localTime) =>
      'You can retake the quiz after $localTime.';

  static String bestScore(double score) =>
      'Best score ${formatPercentage(score)}';

  static String errorBody(String code) => code == ErrorCodes.network
      ? LearningCopy.networkBody
      : LearningCopy.genericBody;
}
