import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/format_percentage.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';

String _count(int n, String one, [String? many]) =>
    n == 1 ? '1 $one' : '$n ${many ?? '${one}s'}';

abstract final class TopicCopy {
  static const title = 'Topic';
  static const video = 'Video';
  static const notes = 'Notes';
  static const practice = 'Practice';
  static const homework = 'Homework';
  static const quiz = 'Quiz';

  static const errorTitle = "Couldn't load topic";
  static String errorBody(String code) => code == ErrorCodes.network
      ? LearningCopy.networkBody
      : LearningCopy.genericBody;

  static const staffOnlyStudents =
      'Practice, homework and the quiz are for students. '
      'Check their questions in the Question bank.';

  // Header and status words.
  static String stepsSummary(String sortLabel, int done, int total) =>
      'Topic $sortLabel \u00b7 $done of $total steps done';
  static String topicLabel(String sortLabel) => 'Topic $sortLabel';
  static const stepDone = 'Done';
  static const stepCurrent = 'Up next';
  static const stepLocked = 'Locked';
  static const stepOpensLater = 'Opens later';
  static const stepReviewNeeded = 'Review needed';
  static const stepWaiting = 'Waiting';

  // What unlocks a locked step.
  static const watchVideoFirst = 'Watch the video first';
  static const openNotesFirst = 'Open the notes first';
  static const finishPracticeFirst = 'Finish practice first';
  static const finishHomeworkFirst = 'Finish homework first';
  static const finishPracticeFirstSentence = 'Finish practice first.';

  // Video.
  static const watchVideo = 'Watch video';
  static const resumeVideo = 'Resume video';
  static const notWatched = 'Not watched yet';
  static const watched = 'Watched';

  static bool isWatched(TopicVideo video) => video.done || video.pct >= 100;

  static String videoStatus(TopicVideo video) {
    if (isWatched(video)) return watched;
    return video.pct <= 0 ? notWatched : '${video.pct}% watched';
  }

  /// Subtopic (unless it repeats the topic's title), length and status.
  static String videoMeta(TopicVideo video, String topicTitle) {
    final seconds = (video.durationS % 60).toString().padLeft(2, '0');
    return [
      if (video.subtopicTitle != topicTitle) ?video.subtopicTitle,
      '${video.durationS ~/ 60}:$seconds',
      videoStatus(video),
    ].join(' \u00b7 ');
  }

  static String videoSummary(List<TopicVideo> videos) {
    final watchedCount = videos.where(isWatched).length;
    if (watchedCount < videos.length) {
      return '$watchedCount of ${videos.length} watched';
    }
    final seconds = videos.fold(0, (sum, v) => sum + v.durationS);
    final minutes = (seconds / 60).ceil();
    return '${_count(videos.length, 'video')} \u00b7 $minutes min';
  }

  static String videoLead(
    List<TopicVideo> videos, {
    required bool staff,
    bool notesNext = false,
  }) {
    final seconds = videos.fold(0, (sum, v) => sum + v.durationS);
    final minutes = (seconds / 60).ceil();
    final lessons =
        '${_count(videos.length, 'video')} \u00b7 about $minutes min.';
    if (staff) return lessons;
    final opens = notesNext ? 'The notes open' : 'Practice opens';
    final them = videos.length == 1 ? 'it' : 'them';
    return '$lessons $opens once you have watched $them.';
  }

  // Notes.
  static const openNotes = 'Open notes';

  static String notesLead({required bool staff}) =>
      staff ? 'Read the notes.' : 'Open the notes to unlock practice.';

  /// Subtopic (unless it repeats the topic's title) and page count, or null.
  static String? noteMeta(TopicNote note, String topicTitle) {
    final parts = [
      if (note.subtopicTitle != topicTitle) ?note.subtopicTitle,
      if (note.pageCount case final pages?) _count(pages, 'page'),
    ];
    return parts.isEmpty ? null : parts.join(' \u00b7 ');
  }

  static String notesSummary(List<TopicNote> notes) {
    final pages = notes.fold(0, (sum, n) => sum + (n.pageCount ?? 0));
    return pages > 0 ? _count(pages, 'page') : _count(notes.length, 'note');
  }

  // Practice.
  static const startPractice = 'Start practice';
  static const continuePractice = 'Continue practice';
  static const practiceMore = 'Practice more';

  static String practiceLead(int remaining) =>
      'Answer ${_count(remaining, 'more question')} to finish this step.';
  static String practiceProgress(int count, int min) =>
      '$count of $min questions answered';
  static String practiceAnswered(int count) =>
      '${_count(count, 'question')} answered';

  // Homework.
  static const homeworkLead = 'Submit the homework to unlock the quiz.';
  static const homeworkNotSubmitted = 'Not submitted yet';
  static const homeworkSubmitted = 'Submitted';
  static String homeworkScore(double score) =>
      'Score ${formatPercentage(score)}';

  // Quiz.
  static const startQuiz = 'Start quiz';
  static const resumeQuiz = 'Resume quiz';
  static const retakeQuiz = 'Retake quiz';
  static const startReview = 'Start review';
  static const continueReview = 'Continue review';
  static String reviewProgress(int answered, int total) =>
      '$answered of $total questions answered';
  static const quizLead =
      'Pass the quiz to finish this topic. '
      'It is timed, and the clock starts when you open it.';
  static const quizInProgressLead =
      'Your quiz is in progress and the clock is running.';
  static const retakeInProgress = 'Retake in progress';
  static String retakeOpens(String localTime) =>
      'The retake opens after $localTime.';
  static const quizNotTaken = 'Not taken yet';
  static const quizPassed = 'Passed';
  static const homeworkNeeded = 'Submit the homework first.';
  static const reviewNeeded =
      'Review your missed skills before retaking the quiz.';
  static String passMarkLine(int passMark) => 'Pass mark $passMark%';
  static String cooldown(String localTime) =>
      'You can retake the quiz after $localTime.';
  static String bestScore(double score) =>
      'Best score ${formatPercentage(score)}';

  // Passed card.
  static const passedTitle = 'Topic passed';
  static const nextTopic = 'Go to next topic';
  static const backToCourse = 'Back to course';
  static const String backButton = backToCourse;
  static String nextTopicLine(String sortLabel, String title) =>
      'Next: $sortLabel $title';
}
