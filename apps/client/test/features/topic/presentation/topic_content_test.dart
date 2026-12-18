import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/theme/app_hues.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_content.dart';
import 'package:sat_east_client/shared/widgets/icon_tile.dart';

void main() {
  TopicDetail topic({
    bool videos = true,
    bool done = false,
    bool staffPreview = false,
    bool notes = true,
    int videoCount = 1,
    TopicHomework homework = const TopicHomework(state: HomeworkState.skipped),
  }) => TopicDetail(
    staffPreview: staffPreview,
    id: 't',
    homework: homework,
    title: 'Topic',
    sortLabel: '1',
    status: TopicStatus.open,
    practiceCount: 0,
    practiceMin: 10,
    quiz: const QuizAvailable(),
    notes: notes ? const [TopicNote(assetId: 'n', title: 'Handout')] : const [],
    notesDone: false,
    videos: videos
        ? [
            for (var i = 0; i < videoCount; i++)
              TopicVideo(
                assetId: i == 0 ? 'v' : 'v$i',
                title: i == 0 ? 'Lesson' : 'Lesson $i',
                durationS: 600,
                provider: VideoProvider.r2Hls,
                pct: 40,
                lastPositionS: 120,
              ),
          ]
        : const [],
    videoDone: done,
  );

  Future<void> pump(
    WidgetTester tester,
    TopicDetail detail, {
    VoidCallback? open,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: TopicContent(
            topic: detail,
            onPractice: () {},
            onQuiz: () {},
            onNotes: (_) => open?.call(),
            onVideo: (_) => open?.call(),
          ),
        ),
      ),
    ),
  );

  testWidgets('LRN-02: video card says practice opens after the video when '
      'there are no notes', (tester) async {
    await pump(tester, topic(notes: false));
    expect(
      find.text(
        '1 video \u00b7 about 10 min. '
        'Practice opens once you have watched it.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('LRN-02: video card says the notes open next when notes are '
      'unopened', (tester) async {
    await pump(tester, topic());
    expect(
      find.text(
        '1 video \u00b7 about 10 min. '
        'The notes open once you have watched it.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('LRN-02: video card uses "them" for several videos', (
    tester,
  ) async {
    await pump(tester, topic(notes: false, videoCount: 2));
    expect(
      find.text(
        '2 videos \u00b7 about 20 min. '
        'Practice opens once you have watched them.',
      ),
      findsOneWidget,
    );
    await pump(tester, topic(videoCount: 2));
    await tester.pump();
    expect(
      find.text(
        '2 videos \u00b7 about 20 min. '
        'The notes open once you have watched them.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('staff_preview: practice, homework and quiz are hidden', (
    tester,
  ) async {
    await pump(
      tester,
      topic(
        staffPreview: true,
        homework: const TopicHomework(state: HomeworkState.available),
      ),
    );
    expect(find.text(TopicCopy.staffOnlyStudents), findsOneWidget);
    expect(find.text(TopicCopy.practice), findsNothing);
    expect(find.text(TopicCopy.startQuiz), findsNothing);
    expect(find.text('Lesson'), findsOneWidget);
    expect(find.text('Handout'), findsOneWidget);
  });

  testWidgets('LRN-02 PRC-02: all five topic steps retain distinct hues', (
    tester,
  ) async {
    await pump(
      tester,
      topic(homework: const TopicHomework(state: HomeworkState.available)),
    );
    final tiles = tester.widgetList<IconTile>(find.byType(IconTile));
    expect(tiles.map((tile) => tile.hue), [
      SubjectHue.blue,
      SubjectHue.teal,
      SubjectHue.violet,
      SubjectHue.amber,
      SubjectHue.rose,
    ]);
    expect(tester.takeException(), isNull);
  });
  testWidgets('LRN-02: Video precedes Notes and shows duration and progress', (
    tester,
  ) async {
    var opened = false;
    await pump(tester, topic(), open: () => opened = true);
    expect(
      tester.getTopLeft(find.text('Video')).dy,
      lessThan(tester.getTopLeft(find.text('Notes')).dy),
    );
    expect(find.textContaining('10:00'), findsOneWidget);
    expect(find.textContaining('40%'), findsOneWidget);
    await tester.tap(find.text('Lesson'));
    expect(opened, isTrue);
  });
  testWidgets(
    'LRN-02: video gate disables notes and practice with priority copy',
    (tester) async {
      var opened = false;
      await pump(tester, topic(), open: () => opened = true);
      expect(find.text(TopicCopy.watchVideoFirst), findsNWidgets(2));
      expect(find.text(TopicCopy.openNotesFirst), findsNothing);
      final note = tester.widget<ListTile>(
        find.ancestor(
          of: find.text('Handout'),
          matching: find.byType(ListTile),
        ),
      );
      expect(note.onTap, isNull);
      expect(note.enabled, isFalse);
      await tester.ensureVisible(find.text('Handout'));
      await tester.tap(find.text('Handout'));
      expect(opened, isFalse);
      // Locked practice shows the lock line instead of a button.
      expect(find.widgetWithText(FilledButton, 'Practice'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Practice'), findsNothing);
    },
  );
  testWidgets('LRN-02: completed video shows check and restores notes gate', (
    tester,
  ) async {
    await pump(tester, topic(done: true));
    expect(find.byIcon(AppIcons.stepDone), findsOneWidget);
    expect(find.text(TopicCopy.stepDone), findsOneWidget);
    expect(find.text(TopicCopy.openNotesFirst), findsOneWidget);
  });
  testWidgets('LRN-02: topic without videos has no Video step', (tester) async {
    await pump(tester, topic(videos: false));
    expect(find.text('Video'), findsNothing);
    expect(find.text(TopicCopy.openNotesFirst), findsOneWidget);
  });
}
