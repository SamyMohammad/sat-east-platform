import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_steps.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';

const _video = TopicVideo(
  assetId: 'v',
  title: 'Lesson',
  durationS: 100,
  provider: VideoProvider.r2Hls,
  pct: 40,
  lastPositionS: 40,
);

TopicDetail _topic({
  bool videoDone = true,
  bool notesDone = true,
  int count = 10,
  HomeworkState homework = HomeworkState.skipped,
  QuizStatus quiz = const QuizAvailable(),
  bool staffPreview = false,
  bool withContent = true,
}) => TopicDetail(
  id: 't',
  title: 'Linear equations',
  sortLabel: '1.1',
  status: TopicStatus.open,
  practiceCount: count,
  practiceMin: 10,
  quiz: quiz,
  videos: withContent ? const [_video] : const [],
  videoDone: videoDone,
  notes: withContent ? const [TopicNote(assetId: 'n', title: 'Notes')] : [],
  notesDone: notesDone,
  homework: TopicHomework(state: homework),
  staffPreview: staffPreview,
);

List<TopicStepState> _states(TopicDetail topic) =>
    topicStepsOf(topic).map((s) => s.state).toList();

void main() {
  test('LRN-02: unwatched video is current and gates notes and practice', () {
    expect(
      _states(
        _topic(
          videoDone: false,
          notesDone: false,
          count: 0,
          quiz: const QuizPracticeNeeded(count: 0, min: 10),
        ),
      ),
      [
        TopicStepState.current,
        TopicStepState.locked,
        TopicStepState.locked,
        TopicStepState.locked,
      ],
    );
  });

  test('PRC-02: practice done makes homework current before the quiz', () {
    final steps = topicStepsOf(
      _topic(
        homework: HomeworkState.available,
        quiz: const QuizHomeworkNeeded(),
      ),
    );
    expect(steps.map((s) => s.kind), TopicStepKind.values);
    expect(steps.map((s) => s.state), [
      TopicStepState.done,
      TopicStepState.done,
      TopicStepState.done,
      TopicStepState.current,
      TopicStepState.locked,
    ]);
  });

  test('PRC-03: a passed quiz leaves no current step', () {
    expect(
      _states(_topic(quiz: const QuizAvailable(passed: true))),
      everyElement(TopicStepState.done),
    );
  });

  test(
    'PRC-02: a passed topic with submitted homework has no current step',
    () {
      final steps = topicStepsOf(
        _topic(
          homework: HomeworkState.submitted,
          quiz: const QuizAvailable(passed: true),
        ),
      );
      expect(steps.map((s) => s.kind), TopicStepKind.values);
      expect(steps.map((s) => s.state), everyElement(TopicStepState.done));
    },
  );

  test('PRC-03: an available unpassed quiz is the current step', () {
    expect(_states(_topic()).last, TopicStepState.current);
  });

  test('PRC-03: topic without video or notes starts at practice', () {
    final steps = topicStepsOf(
      _topic(
        withContent: false,
        count: 3,
        quiz: const QuizPracticeNeeded(count: 3, min: 10),
      ),
    );
    expect(steps.map((s) => s.kind), [
      TopicStepKind.practice,
      TopicStepKind.quiz,
    ]);
    expect(steps.first.state, TopicStepState.current);
  });

  test('staff_preview: only video and notes are listed', () {
    final steps = topicStepsOf(_topic(staffPreview: true));
    expect(steps.map((s) => s.kind), [
      TopicStepKind.video,
      TopicStepKind.notes,
    ]);
    expect(steps.map((s) => s.state), everyElement(TopicStepState.done));
  });
}
