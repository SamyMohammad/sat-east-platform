@Tags(['golden'])
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_link.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_cubit.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_state.dart';
import 'package:sat_east_client/features/topic/presentation/screens/topic_screen.dart';

import '../../core/router/fake_topic_cubit.dart';
import 'feature_golden_harness.dart';

TopicVideo _video(
  String id,
  String title, {
  int pct = 100,
  bool done = true,
  int durationS = 540,
  String subtopic = 'Linear equations',
}) => TopicVideo(
  assetId: id,
  title: title,
  subtopicTitle: subtopic,
  durationS: durationS,
  provider: VideoProvider.r2Hls,
  pct: pct,
  lastPositionS: 0,
  done: done,
);

final List<TopicVideo> _watchedVideos = [
  _video('v1', 'Solving one-step equations'),
  _video('v2', 'Solving two-step equations', subtopic: 'Two-step equations'),
];

const _notes = [
  TopicNote(
    assetId: 'n1',
    title: 'Linear equations notes',
    subtopicTitle: 'Linear equations',
    pageCount: 14,
  ),
];

const _next = TopicLink(
  id: 't2',
  title: 'Systems of equations',
  sortLabel: '1.2',
);

TopicDetail _topic({
  List<TopicVideo>? videos,
  bool videoDone = true,
  List<TopicNote> notes = _notes,
  bool notesDone = true,
  int practiceCount = 10,
  TopicHomework homework = const TopicHomework(state: HomeworkState.skipped),
  QuizStatus quiz = const QuizAvailable(),
  bool staff = false,
  TopicLink? next,
}) => TopicDetail(
  id: 't1',
  title: 'Linear equations',
  sortLabel: '1.1',
  status: TopicStatus.open,
  practiceCount: practiceCount,
  practiceMin: 10,
  quiz: quiz,
  homework: homework,
  notes: notes,
  notesDone: notesDone,
  videos: videos ?? _watchedVideos,
  videoDone: videoDone,
  staffPreview: staff,
  nextTopic: next,
  passMark: 75,
);

final TopicDetail _midway = _topic(
  practiceCount: 4,
  homework: const TopicHomework(state: HomeworkState.lockedByPractice),
  quiz: const QuizPracticeNeeded(count: 4, min: 10),
);

final TopicDetail _passedNext = _topic(
  videos: [
    _video('v1', 'Solving one-step equations'),
    _video('v2', 'Solving two-step equations', pct: 0, done: false),
    _video('v3', 'Equations with variables on both sides', pct: 0, done: false),
  ],
  practiceCount: 11,
  homework: const TopicHomework(
    state: HomeworkState.submitted,
    attemptId: 'hw1',
    scorePct: 85,
    total: 20,
  ),
  quiz: const QuizAvailable(bestScorePct: 100, passed: true),
  next: _next,
);

final _states = <String, TopicDetail>{
  'midway': _midway,
  'video_first': _topic(
    videos: [
      _video('v1', 'Solving one-step equations', pct: 62, done: false),
      _video('v2', 'Solving two-step equations', pct: 0, done: false),
    ],
    videoDone: false,
    notesDone: false,
    practiceCount: 0,
    homework: const TopicHomework(state: HomeworkState.lockedByPractice),
    quiz: const QuizPracticeNeeded(count: 0, min: 10),
  ),
  'quiz_ready': _topic(),
  // Built from a local DateTime so the printed time is the same everywhere.
  'cooldown': _topic(
    quiz: QuizCooldown(
      availableAt: DateTime(2026, 10, 18, 12, 30),
      bestScorePct: 60,
    ),
  ),
  'review_needed': _topic(
    quiz: QuizReviewNeeded(
      availableAt: DateTime(2026, 10, 18, 12, 30),
      bestScorePct: 60,
    ),
  ),
  'review_started': _topic(
    quiz: QuizReviewNeeded(
      availableAt: DateTime(2026, 10, 18, 12, 30),
      started: true,
      answered: 3,
      total: 8,
      bestScorePct: 60,
    ),
  ),
  'passed_next': _passedNext,
  'passed_no_next': _topic(
    practiceCount: 11,
    homework: const TopicHomework(
      state: HomeworkState.submitted,
      attemptId: 'hw1',
      scorePct: 85,
      total: 20,
    ),
    quiz: const QuizAvailable(bestScorePct: 100, passed: true),
  ),
  'staff': _topic(notesDone: false, staff: true),
  'midway_video_open': _midway,
  'homework_current': _topic(
    homework: const TopicHomework(
      state: HomeworkState.inProgress,
      answered: 8,
      total: 20,
    ),
    quiz: const QuizHomeworkNeeded(),
  ),
  'quiz_in_progress': _topic(quiz: const QuizInProgress(attemptId: 'a1')),
  'passed_retake': _topic(
    practiceCount: 11,
    homework: const TopicHomework(
      state: HomeworkState.submitted,
      attemptId: 'hw1',
      scorePct: 85,
      total: 20,
    ),
    quiz: const QuizInProgress(
      attemptId: 'a2',
      bestScorePct: 100,
      passed: true,
    ),
    next: _next,
  ),
};

/// States shot at 360 only.
const _narrowOnly = {'homework_current', 'quiz_in_progress', 'passed_retake'};

void main() {
  Future<void> golden(
    WidgetTester tester,
    String state, {
    required double width,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    String suffix = '',
  }) async {
    final cubit = FakeTopicCubit();
    whenListen(
      cubit,
      const Stream<TopicState>.empty(),
      initialState: TopicLoaded(_states[state]!),
    );
    await expectFeatureGolden(
      tester,
      name: 'topic_${state}_${brightness.name}_${width.toInt()}$suffix',
      width: width,
      // Tall enough that the whole page shows.
      height: width < 600 ? (textScale > 1 ? 3200 : 1500) : 1200,
      brightness: brightness,
      textScale: textScale,
      location: '/courses/topics/t1',
      child: BlocProvider<TopicCubit>.value(
        value: cubit,
        child: const Scaffold(body: TopicView(topicId: 't1')),
      ),
      interact: state == 'midway_video_open'
          ? (t) => t.tap(find.text('2 videos \u00b7 18 min'))
          : null,
    );
  }

  for (final state in _states.keys) {
    for (final width in [360.0, if (!_narrowOnly.contains(state)) 1280.0]) {
      testWidgets('PRC-03 LRN-02: golden topic $state light $width', (
        tester,
      ) async {
        await golden(tester, state, width: width);
      });
    }
  }

  for (final state in ['midway', 'passed_next']) {
    for (final width in [360.0, 1280.0]) {
      testWidgets('LRN-02: golden topic $state dark $width', (tester) async {
        await golden(
          tester,
          state,
          width: width,
          brightness: Brightness.dark,
        );
      });
    }
  }

  testWidgets('LRN-02: golden topic midway light 360 at 2x text', (
    tester,
  ) async {
    await golden(tester, 'midway', width: 360, textScale: 2, suffix: '_text2');
  });
}
