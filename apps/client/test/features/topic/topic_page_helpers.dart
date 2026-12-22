import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_link.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_content.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

TopicVideo testVideo(
  int i, {
  int pct = 100,
  bool done = true,
  int durationS = 600,
  String? subtopic,
}) => TopicVideo(
  assetId: 'v$i',
  title: 'Lesson $i',
  subtopicTitle: subtopic,
  durationS: durationS,
  provider: VideoProvider.r2Hls,
  pct: pct,
  lastPositionS: 0,
  done: done,
);

const testNote = TopicNote(assetId: 'n1', title: 'Handout', pageCount: 14);

const testNext = TopicLink(
  id: 't2',
  title: 'Systems of equations',
  sortLabel: '1.2',
);

/// A topic with every step present; the defaults are a topic whose video,
/// notes and practice are done and whose quiz can be started.
TopicDetail buildTopic({
  List<TopicVideo>? videos,
  bool videoDone = true,
  List<TopicNote> notes = const [testNote],
  bool notesDone = true,
  int practiceCount = 10,
  int practiceMin = 10,
  TopicHomework homework = const TopicHomework(state: HomeworkState.skipped),
  QuizStatus quiz = const QuizAvailable(),
  bool staff = false,
  TopicLink? next,
  int? passMark = 75,
}) => TopicDetail(
  id: 't1',
  title: 'Linear Equations',
  sortLabel: '1.1',
  status: TopicStatus.open,
  practiceCount: practiceCount,
  practiceMin: practiceMin,
  quiz: quiz,
  homework: homework,
  notes: notes,
  notesDone: notesDone,
  videos: videos ?? [testVideo(1), testVideo(2, durationS: 480)],
  videoDone: videoDone,
  staffPreview: staff,
  nextTopic: next,
  passMark: passMark,
);

/// Midway through the approved picture: video and notes done, practice at
/// 4 of 10, homework and the quiz locked.
TopicDetail midwayTopic() => buildTopic(
  practiceCount: 4,
  homework: const TopicHomework(state: HomeworkState.lockedByPractice),
  quiz: const QuizPracticeNeeded(count: 4, min: 10),
);

/// Calls recorded by [pumpTopic].
class TopicCalls {
  final List<String> log = [];
}

Future<TopicCalls> pumpTopic(
  WidgetTester tester,
  TopicDetail topic, {
  double width = 360,
  double scale = 1,
  bool reduceMotion = false,
  TopicCalls? calls,
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final log = calls ?? TopicCalls();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 1800),
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduceMotion,
          ),
          child: SingleChildScrollView(
            child: TopicContent(
              topic: topic,
              onPractice: () => log.log.add('practice'),
              onQuiz: () => log.log.add('quiz'),
              onReview: () => log.log.add('review'),
              onVideo: (v) => log.log.add('video:${v.assetId}'),
              onNotes: (n) => log.log.add('notes:${n.assetId}'),
              onHomework: () => log.log.add('homework'),
              onReport: (id) => log.log.add('report:$id'),
              onNextTopic: (n) => log.log.add('next:${n.id}'),
              onBackToCourse: () => log.log.add('course'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return log;
}

int primaryButtons(WidgetTester tester) => tester
    .widgetList<LoadingButton>(find.byType(LoadingButton))
    .where((b) => b.variant == AppButtonVariant.primary)
    .length;

/// The [LoadingButton] labelled [label].
Finder loadingButton(String label) => find.byWidgetPredicate(
  (w) => w is LoadingButton && w.label == label,
);

LoadingButton buttonWith(WidgetTester tester, String label) =>
    tester.widget<LoadingButton>(loadingButton(label));
