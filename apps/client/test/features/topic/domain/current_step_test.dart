import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_steps.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';

TopicVideo video(String id, int pct, {bool done = false}) => TopicVideo(
  assetId: id,
  title: id,
  durationS: 100,
  provider: VideoProvider.r2Hls,
  pct: pct,
  lastPositionS: pct,
  done: done,
);

TopicDetail topic({
  List<TopicVideo> videos = const [],
  bool videoDone = true,
  List<TopicNote> notes = const [],
  bool notesDone = true,
  int count = 5,
  int min = 5,
  HomeworkState homework = HomeworkState.skipped,
}) => TopicDetail(
  id: 'topic-id',
  title: 'Linear equations',
  sortLabel: '1.2',
  status: TopicStatus.open,
  practiceCount: count,
  practiceMin: min,
  quiz: const QuizAvailable(),
  videos: videos,
  videoDone: videoDone,
  notes: notes,
  notesDone: notesDone,
  homework: TopicHomework(state: homework),
);

const List<TopicStepKind> _practiceQuiz = [
  TopicStepKind.practice,
  TopicStepKind.quiz,
];
const List<TopicStepKind> _videoPracticeQuiz = [
  TopicStepKind.video,
  TopicStepKind.practice,
  TopicStepKind.quiz,
];
const List<TopicStepKind> _practiceHomeworkQuiz = [
  TopicStepKind.practice,
  TopicStepKind.homework,
  TopicStepKind.quiz,
];

void main() {
  const note = TopicNote(assetId: 'note-id', title: 'Notes');
  test('LRN-07: no videos skips to notes', () {
    expect(
      currentStepOf(topic(videoDone: false, notes: [note], notesDone: false)),
      const NotesStep(
        note,
        steps: [
          TopicStepKind.notes,
          TopicStepKind.practice,
          TopicStepKind.quiz,
        ],
      ),
    );
  });
  test('LRN-07: unfinished video is the current step', () {
    final unfinished = video('second', 90);
    expect(
      currentStepOf(
        topic(
          videos: [video('first', 100), unfinished, video('third', 79)],
          videoDone: false,
        ),
      ),
      VideoStep(unfinished, steps: _videoPracticeQuiz),
    );
    expect(
      currentStepOf(topic(videos: [unfinished], videoDone: false)).index,
      1,
    );
  });
  test('LRN-07: no notes skips to practice', () {
    expect(
      currentStepOf(topic(notesDone: false, count: 0)),
      const PracticeStep(0, 5, steps: _practiceQuiz),
    );
  });
  test('LRN-07: practice below min', () {
    final step = currentStepOf(topic(count: 4));
    expect(step, const PracticeStep(4, 5, steps: _practiceQuiz));
    expect(step.index, 1);
  });
  test('LRN-07: homework in progress', () {
    final step = currentStepOf(topic(homework: HomeworkState.inProgress));
    expect(
      step,
      const HomeworkStep(
        TopicHomework(state: HomeworkState.inProgress),
        steps: _practiceHomeworkQuiz,
      ),
    );
    expect(step.index, 2);
  });
  test('LRN-07: submitted and skipped homework go to quiz', () {
    for (final (state, steps) in [
      (HomeworkState.submitted, _practiceHomeworkQuiz),
      (HomeworkState.skipped, _practiceQuiz),
    ]) {
      final step = currentStepOf(topic(homework: state));
      expect(step, QuizStep(const QuizAvailable(), steps: steps));
      expect(step.index, steps.length);
    }
  });
  test('LRN-07: video falls back to first when all are fully watched', () {
    final first = video('first', 100);
    expect(
      currentStepOf(
        topic(videos: [first, video('second', 100)], videoDone: false),
      ),
      VideoStep(first, steps: _videoPracticeQuiz),
    );
  });
  test('LRN-02: resume skips a video done at 92% for the unwatched one', () {
    final second = video('second', 0);
    expect(
      currentStepOf(
        topic(
          videos: [video('first', 92, done: true), second],
          videoDone: false,
        ),
      ),
      VideoStep(second, steps: _videoPracticeQuiz),
    );
  });
  test('LRN-02: without the done flag a video at 92% is still resumed', () {
    final first = video('first', 92);
    expect(
      currentStepOf(
        topic(videos: [first, video('second', 0)], videoDone: false),
      ),
      VideoStep(first, steps: _videoPracticeQuiz),
    );
  });
  test('LRN-02: falls back to the first video when all are done', () {
    final first = video('first', 92, done: true);
    expect(
      currentStepOf(
        topic(
          videos: [first, video('second', 95, done: true)],
          videoDone: false,
        ),
      ),
      VideoStep(first, steps: _videoPracticeQuiz),
    );
  });
  test('LRN-07: notes use first asset and index two', () {
    final step = currentStepOf(
      topic(
        videos: [video('watched', 100, done: true)],
        notes: [note],
        notesDone: false,
      ),
    );
    expect(
      step,
      const NotesStep(
        note,
        steps: [
          TopicStepKind.video,
          TopicStepKind.notes,
          TopicStepKind.practice,
          TopicStepKind.quiz,
        ],
      ),
    );
    expect(step.index, 2);
  });
  test('LRN-01: position and total count only the steps the topic has', () {
    final unwatched = video('v1', 0);
    for (final (detail, line) in [
      (
        topic(
          videos: [unwatched],
          videoDone: false,
          homework: HomeworkState.available,
        ),
        'In progress · step 1 of 4',
      ),
      (
        topic(count: 0, homework: HomeworkState.lockedByPractice),
        'In progress · step 1 of 3',
      ),
      (topic(), 'In progress · step 2 of 2'),
    ]) {
      expect(CourseMapCopy.inProgress(currentStepOf(detail)), line);
      expect(line, endsWith('of ${topicStepsOf(detail).length}'));
    }
  });
  test('LRN-07: available homework is the current step', () {
    expect(
      currentStepOf(topic(homework: HomeworkState.available)),
      const HomeworkStep(
        TopicHomework(state: HomeworkState.available),
        steps: _practiceHomeworkQuiz,
      ),
    );
  });
}
