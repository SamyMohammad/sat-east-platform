import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/shared/widgets/app_progress.dart';
import 'package:sat_east_client/shared/widgets/focus_ring.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

import '../topic_page_helpers.dart';

void main() {
  group('LRN-02 states: the one current card', () {
    testWidgets('video not done: Watch video is the only primary', (
      tester,
    ) async {
      final calls = await pumpTopic(
        tester,
        buildTopic(
          videos: [testVideo(1, pct: 0, done: false)],
          videoDone: false,
          notesDone: false,
          practiceCount: 0,
          homework: const TopicHomework(state: HomeworkState.lockedByPractice),
          quiz: const QuizPracticeNeeded(count: 0, min: 10),
        ),
      );
      expect(primaryButtons(tester), 1);
      expect(
        buttonWith(tester, 'Watch video').variant,
        AppButtonVariant.primary,
      );
      expect(find.text('Up next'), findsOneWidget);
      // Two steps wait on the video: notes and practice name it.
      expect(find.text('Watch the video first'), findsNWidgets(2));
      expect(find.text('Finish practice first'), findsNWidgets(2));
      await tester.tap(loadingButton('Watch video'));
      expect(calls.log, ['video:v1']);
    });

    testWidgets('video partly watched: Resume video opens that video', (
      tester,
    ) async {
      final calls = await pumpTopic(
        tester,
        buildTopic(
          videos: [testVideo(1), testVideo(2, pct: 40, done: false)],
          videoDone: false,
          practiceCount: 0,
        ),
      );
      await tester.tap(loadingButton('Resume video'));
      expect(calls.log, ['video:v2']);
      expect(primaryButtons(tester), 1);
    });

    testWidgets('video copy names notes when they exist, else practice', (
      tester,
    ) async {
      final video = [testVideo(1, pct: 0, done: false)];
      await pumpTopic(
        tester,
        buildTopic(videos: video, videoDone: false, notesDone: false),
      );
      expect(
        find.text(
          '1 video \u00b7 about 10 min. '
          'The notes open once you have watched it.',
        ),
        findsOneWidget,
      );
      await pumpTopic(
        tester,
        buildTopic(videos: video, videoDone: false, notes: const []),
      );
      expect(
        find.text(
          '1 video \u00b7 about 10 min. '
          'Practice opens once you have watched it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('notes not opened: Open notes is the only primary', (
      tester,
    ) async {
      final calls = await pumpTopic(
        tester,
        buildTopic(notesDone: false, practiceCount: 0),
      );
      expect(primaryButtons(tester), 1);
      expect(find.text('Open the notes to unlock practice.'), findsOneWidget);
      await tester.tap(loadingButton('Open notes'));
      expect(calls.log, ['notes:n1']);
    });

    testWidgets('practice below the minimum: remaining count and progress', (
      tester,
    ) async {
      final calls = await pumpTopic(tester, midwayTopic());
      expect(
        find.text('Answer 6 more questions to finish this step.'),
        findsOneWidget,
      );
      expect(find.text('4 of 10 questions answered'), findsWidgets);
      expect(primaryButtons(tester), 1);
      await tester.tap(loadingButton('Continue practice'));
      expect(calls.log, ['practice']);
    });

    testWidgets('practice one question short is singular', (tester) async {
      await pumpTopic(
        tester,
        buildTopic(
          practiceCount: 9,
          homework: const TopicHomework(state: HomeworkState.lockedByPractice),
          quiz: const QuizPracticeNeeded(count: 9, min: 10),
        ),
      );
      expect(
        find.text('Answer 1 more question to finish this step.'),
        findsOneWidget,
      );
    });

    testWidgets('practice not started says Start practice', (tester) async {
      await pumpTopic(tester, buildTopic(practiceCount: 0));
      expect(buttonWith(tester, 'Start practice').variant, isNotNull);
      expect(primaryButtons(tester), 1);
    });

    for (final (state, label) in [
      (HomeworkState.available, 'Start homework'),
      (HomeworkState.inProgress, 'Continue homework (8 / 20 answered)'),
    ]) {
      testWidgets('PRC-02 homework ${state.name}: $label is primary', (
        tester,
      ) async {
        final calls = await pumpTopic(
          tester,
          buildTopic(
            homework: TopicHomework(state: state, answered: 8, total: 20),
            quiz: const QuizHomeworkNeeded(),
          ),
        );
        expect(primaryButtons(tester), 1);
        expect(find.text('Submit the homework to unlock the quiz.'), findsOne);
        await tester.tap(loadingButton(label));
        expect(calls.log, ['homework']);
        expect(find.text('Finish homework first'), findsOneWidget);
      });
    }

    testWidgets('PRC-03 quiz available: pass mark comes from the topic', (
      tester,
    ) async {
      final calls = await pumpTopic(
        tester,
        buildTopic(quiz: const QuizAvailable(bestScorePct: 60), passMark: 80),
      );
      expect(find.text('Pass mark 80%'), findsOneWidget);
      expect(find.text('Best score 60%'), findsOneWidget);
      expect(
        buttonWith(tester, 'Start quiz').variant,
        AppButtonVariant.primary,
      );
      expect(primaryButtons(tester), 1);
      await tester.tap(loadingButton('Start quiz'));
      expect(calls.log, ['quiz']);
    });

    testWidgets('PRC-03 quiz in progress: Resume quiz is primary', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(quiz: const QuizInProgress(attemptId: 'a1')),
      );
      expect(
        buttonWith(tester, 'Resume quiz').variant,
        AppButtonVariant.primary,
      );
      expect(primaryButtons(tester), 1);
    });

    testWidgets('PRC-03 quiz without a pass mark omits the line', (
      tester,
    ) async {
      await pumpTopic(tester, buildTopic(passMark: null));
      expect(find.textContaining('Pass mark'), findsNothing);
      expect(find.textContaining('75'), findsNothing);
    });

    testWidgets('PRC-03 cooldown explains the wait and has no button', (
      tester,
    ) async {
      final at = DateTime.utc(2026, 10, 18, 12, 30);
      await pumpTopic(tester, buildTopic(quiz: QuizCooldown(availableAt: at)));
      expect(find.textContaining('You can retake the quiz after'), findsOne);
      expect(find.byType(LoadingButton), findsNothing);
      expect(primaryButtons(tester), 0);
    });

    testWidgets('LRN-04 review needed explains and offers Start review', (
      tester,
    ) async {
      final calls = await pumpTopic(
        tester,
        buildTopic(quiz: const QuizReviewNeeded()),
      );
      expect(
        find.text('Review your missed skills before retaking the quiz.'),
        findsOneWidget,
      );
      expect(find.byType(LoadingButton), findsOneWidget);
      expect(
        buttonWith(tester, 'Start review').variant,
        AppButtonVariant.primary,
      );
      expect(find.textContaining('of 10 questions answered'), findsNothing);
      expect(find.text('Start quiz'), findsNothing);
      await tester.tap(loadingButton('Start review'));
      expect(calls.log, ['review']);
    });

    testWidgets('LRN-04 a started review continues and shows progress', (
      tester,
    ) async {
      final calls = await pumpTopic(
        tester,
        buildTopic(
          quiz: const QuizReviewNeeded(started: true, answered: 3, total: 10),
        ),
      );
      expect(find.text('3 of 10 questions answered'), findsOneWidget);
      expect(find.text('Start review'), findsNothing);
      await tester.tap(loadingButton('Continue review'));
      expect(calls.log, ['review']);
    });
  });

  group('LRN-02 states: passed', () {
    TopicDetail passed({
      QuizStatus quiz = const QuizAvailable(bestScorePct: 100, passed: true),
      bool withNext = true,
    }) => buildTopic(
      quiz: quiz,
      next: withNext ? testNext : null,
      homework: const TopicHomework(
        state: HomeworkState.submitted,
        attemptId: 'hw1',
        scorePct: 85,
      ),
    );

    testWidgets('passed with a next topic leads on to it', (tester) async {
      final calls = await pumpTopic(tester, passed());
      expect(find.text('Topic passed'), findsOneWidget);
      expect(find.text('Best score 100%'), findsWidgets);
      expect(find.text('Next: 1.2 Systems of equations'), findsOneWidget);
      expect(primaryButtons(tester), 1);
      expect(find.text('Up next'), findsNothing);
      await tester.tap(loadingButton('Go to next topic'));
      expect(calls.log, ['next:t2']);
    });

    testWidgets('passed without a next topic goes back to the course', (
      tester,
    ) async {
      final calls = await pumpTopic(tester, passed(withNext: false));
      expect(find.textContaining('Next:'), findsNothing);
      expect(find.text('Go to next topic'), findsNothing);
      await tester.tap(loadingButton('Back to course'));
      expect(calls.log, ['course']);
    });

    testWidgets('retake in progress keeps the only primary on the card', (
      tester,
    ) async {
      final calls = await pumpTopic(
        tester,
        passed(
          quiz: const QuizInProgress(
            attemptId: 'a2',
            bestScorePct: 100,
            passed: true,
          ),
        ),
      );
      expect(loadingButton('Resume quiz'), findsNothing);
      expect(find.text('Retake in progress'), findsOneWidget);
      await tester.tap(find.text('Retake in progress'));
      await tester.pumpAndSettle();
      expect(
        buttonWith(tester, 'Resume quiz').variant,
        AppButtonVariant.secondary,
      );
      expect(primaryButtons(tester), 1);
      await tester.tap(loadingButton('Resume quiz'));
      expect(calls.log, ['quiz']);
    });

    testWidgets('PRC-03 a passed quiz row offers Retake quiz, secondary', (
      tester,
    ) async {
      await pumpTopic(tester, passed());
      await tester.tap(find.text('Best score 100%').last);
      await tester.pumpAndSettle();
      expect(
        buttonWith(tester, 'Retake quiz').variant,
        AppButtonVariant.secondary,
      );
      expect(find.text('Pass mark 75%'), findsOneWidget);
      expect(primaryButtons(tester), 1);
    });

    testWidgets('submitted homework stays, with score and View report', (
      tester,
    ) async {
      final calls = await pumpTopic(tester, passed());
      expect(find.text('Score 85%'), findsOneWidget);
      await tester.tap(find.text('Score 85%'));
      await tester.pumpAndSettle();
      expect(
        buttonWith(tester, 'View report').variant,
        AppButtonVariant.secondary,
      );
      await tester.tap(loadingButton('View report'));
      expect(calls.log, ['report:hw1']);
    });
  });

  group('LRN-02 states: staff preview', () {
    testWidgets('shows video and notes only, with one line about the rest', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(videoDone: false, notesDone: false, staff: true),
      );
      expect(find.textContaining('are for students'), findsOneWidget);
      expect(find.text('Practice'), findsNothing);
      expect(find.text('Quiz'), findsNothing);
      expect(find.text('Topic passed'), findsNothing);
      // No unlock promise: staff are not gated.
      expect(find.textContaining('unlock'), findsNothing);
      expect(find.textContaining('once you have watched'), findsNothing);
    });
  });

  group('LRN-02 rows: done and locked', () {
    testWidgets('done rows are one line and open and close by tap', (
      tester,
    ) async {
      await pumpTopic(tester, midwayTopic());
      expect(find.text('2 videos \u00b7 18 min'), findsNothing);
      expect(find.text('14 pages'), findsNothing);
      expect(find.text('Done'), findsNWidgets(2));
      expect(find.text('Lesson 1'), findsNothing);
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(find.text('Lesson 1'), findsOneWidget);
      expect(find.text('Lesson 2'), findsOneWidget);
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(find.text('Lesson 1'), findsNothing);
    });

    testWidgets('done rows open and close from the keyboard', (tester) async {
      await pumpTopic(tester, midwayTopic());
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Lesson 1'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.text('Lesson 1'), findsNothing);
    });

    testWidgets('a done row exposes its button and expanded state', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpTopic(tester, midwayTopic());
      Matcher expanded({required bool value}) => isSemantics(
        isButton: true,
        hasExpandedState: true,
        isExpanded: value,
      );
      final row = find.text('Video');
      expect(tester.getSemantics(row), expanded(value: false));
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(row), expanded(value: true));
      handle.dispose();
    });

    testWidgets('LRN-02: a done row opens under reduced motion', (
      tester,
    ) async {
      await pumpTopic(tester, midwayTopic(), reduceMotion: true);
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Lesson 1'), findsOneWidget);
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Lesson 1'), findsNothing);
    });

    testWidgets('a done row is at least 48px tall', (tester) async {
      await pumpTopic(tester, midwayTopic());
      final row = find.ancestor(
        of: find.text('Video'),
        matching: find.byType(FocusRing),
      );
      expect(
        tester.getSize(row.first).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('locked rows name what unlocks them and do not respond', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpTopic(tester, midwayTopic());
      expect(find.text('Finish practice first'), findsNWidgets(2));
      expect(find.text('Locked'), findsNWidgets(2));
      expect(
        tester.getSemantics(find.text('Finish practice first').first),
        isNot(isSemantics(isButton: true)),
      );
      await tester.tap(find.text('Finish practice first').first);
      await tester.pumpAndSettle();
      expect(find.byType(AnimatedSize), findsNWidgets(2));
      expect(primaryButtons(tester), 1);
      handle.dispose();
    });

    testWidgets('quiz locked behind homework says Finish homework first', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(
          homework: const TopicHomework(state: HomeworkState.available),
          quiz: const QuizHomeworkNeeded(),
        ),
      );
      expect(find.text('Finish homework first'), findsOneWidget);
    });

    testWidgets('stale open state is dropped when a step changes state', (
      tester,
    ) async {
      final calls = TopicCalls();
      await pumpTopic(tester, buildTopic(), calls: calls);
      await tester.tap(find.text('Practice'));
      await tester.pumpAndSettle();
      expect(find.text('Practice more'), findsOneWidget);
      // A reload moves practice back to the current step...
      await pumpTopic(tester, buildTopic(practiceCount: 3), calls: calls);
      await tester.pumpAndSettle();
      expect(find.text('Continue practice'), findsOneWidget);
      // ...and when it is done again its row starts closed.
      await pumpTopic(tester, buildTopic(), calls: calls);
      await tester.pumpAndSettle();
      expect(find.text('10 questions answered'), findsNothing);
      expect(find.text('Practice more'), findsNothing);
    });
  });

  group('LRN-02 copy', () {
    testWidgets('header reads Topic 1.1 and the steps done', (tester) async {
      await pumpTopic(tester, midwayTopic());
      expect(find.text('Linear Equations'), findsOneWidget);
      expect(find.text('Topic 1.1 \u00b7 2 of 5 steps done'), findsOneWidget);
    });

    testWidgets('video words: not watched, partly watched, watched', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(
          videos: [
            testVideo(1, pct: 0, done: false),
            testVideo(2, pct: 66, done: false),
            testVideo(3),
          ],
          videoDone: false,
        ),
      );
      expect(find.textContaining('Not watched yet'), findsOneWidget);
      expect(find.textContaining('66% watched'), findsOneWidget);
      expect(find.textContaining('\u00b7 Watched'), findsOneWidget);
      expect(find.textContaining('0%'), findsNothing);
      expect(find.textContaining('100%'), findsNothing);
      // The bar shows for the partly watched video only.
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('a done step with unwatched videos says how many', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(
          videos: [
            testVideo(1),
            testVideo(2, pct: 0, done: false),
            testVideo(3, pct: 0, done: false),
          ],
          practiceCount: 0,
        ),
      );
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 3 watched'), findsOneWidget);
    });

    testWidgets('singular and plural counts', (tester) async {
      await pumpTopic(
        tester,
        buildTopic(
          videos: [testVideo(1)],
          notes: const [TopicNote(assetId: 'n', title: 'H', pageCount: 1)],
        ),
      );
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(find.text('1 video \u00b7 10 min'), findsOneWidget);
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      expect(find.text('1 page'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'H'),
          matching: find.text('1 page'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('11 answered questions never read 11 of 10', (tester) async {
      await pumpTopic(tester, buildTopic(practiceCount: 11));
      await tester.tap(find.text('Practice'));
      await tester.pumpAndSettle();
      expect(find.text('11 questions answered'), findsOneWidget);
      expect(find.textContaining('11 of 10'), findsNothing);
    });

    testWidgets('one answered question is singular', (tester) async {
      await pumpTopic(tester, buildTopic(practiceCount: 1, practiceMin: 1));
      await tester.tap(find.text('Practice'));
      await tester.pumpAndSettle();
      expect(find.text('1 question answered'), findsOneWidget);
    });

    testWidgets('no overflow at 360px with 2x text', (tester) async {
      for (final topic in [
        midwayTopic(),
        buildTopic(
          quiz: const QuizAvailable(bestScorePct: 100, passed: true),
          next: testNext,
        ),
        buildTopic(quiz: QuizCooldown(availableAt: DateTime.utc(2026, 10, 18))),
        buildTopic(quiz: const QuizReviewNeeded()),
        buildTopic(
          quiz: const QuizReviewNeeded(started: true, answered: 3, total: 10),
        ),
      ]) {
        await pumpTopic(tester, topic, scale: 2);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('no overflow at 1280px', (tester) async {
      await pumpTopic(tester, midwayTopic(), width: 1280);
      expect(tester.takeException(), isNull);
    });
  });

  group('LRN-02 review round', () {
    testWidgets('quiz lead says it is timed; in progress says the clock runs', (
      tester,
    ) async {
      await pumpTopic(tester, buildTopic());
      expect(
        find.text(
          'Pass the quiz to finish this topic. '
          'It is timed, and the clock starts when you open it.',
        ),
        findsOneWidget,
      );
      await pumpTopic(
        tester,
        buildTopic(quiz: const QuizInProgress(attemptId: 'a1')),
      );
      expect(
        find.text('Your quiz is in progress and the clock is running.'),
        findsOneWidget,
      );
    });

    testWidgets('review needed names when the retake opens', (tester) async {
      await pumpTopic(
        tester,
        buildTopic(
          quiz: QuizReviewNeeded(availableAt: DateTime(2026, 10, 18, 12, 30)),
        ),
      );
      expect(find.textContaining('The retake opens after'), findsOneWidget);
      expect(
        find.textContaining('Review your missed skills'),
        findsOneWidget,
      );
      await pumpTopic(tester, buildTopic(quiz: const QuizReviewNeeded()));
      expect(find.textContaining('The retake opens after'), findsNothing);
    });

    testWidgets('current step status is an icon and a word', (tester) async {
      Future<void> expectStatus(
        TopicDetail topic,
        String word,
        IconData icon,
      ) async {
        await pumpTopic(tester, topic);
        final row = find.ancestor(
          of: find.text(word),
          matching: find.byType(Row),
        );
        expect(
          find.descendant(of: row.first, matching: find.byIcon(icon)),
          findsOneWidget,
          reason: word,
        );
      }

      await expectStatus(midwayTopic(), 'Up next', AppIcons.forward);
      await expectStatus(
        buildTopic(quiz: QuizCooldown(availableAt: DateTime(2026, 10, 18))),
        'Opens later',
        AppIcons.time,
      );
      await expectStatus(
        buildTopic(quiz: const QuizReviewNeeded()),
        'Review needed',
        AppIcons.reviewQueue,
      );
      await expectStatus(
        buildTopic(
          homework: const TopicHomework(state: HomeworkState.lockedByPractice),
          quiz: const QuizHomeworkNeeded(),
        ),
        'Waiting',
        AppIcons.time,
      );
    });

    testWidgets('the primary button sits above the list in video and notes', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(
          videos: [testVideo(1, pct: 0, done: false)],
          videoDone: false,
          notesDone: false,
        ),
      );
      expect(
        tester.getTopLeft(loadingButton('Watch video')).dy,
        lessThan(tester.getTopLeft(find.text('Lesson 1')).dy),
      );
      await pumpTopic(tester, buildTopic(notesDone: false));
      expect(
        tester.getTopLeft(loadingButton('Open notes')).dy,
        lessThan(tester.getTopLeft(find.text('Handout')).dy),
      );
    });

    testWidgets('a subtopic equal to the topic title is left out', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(
          videos: [
            testVideo(1, pct: 0, done: false, subtopic: 'Linear Equations'),
            testVideo(2, pct: 0, done: false, subtopic: 'Two-step equations'),
          ],
          videoDone: false,
          notes: const [
            TopicNote(
              assetId: 'n',
              title: 'Handout',
              subtopicTitle: 'Linear Equations',
            ),
          ],
        ),
      );
      expect(find.text('10:00 \u00b7 Not watched yet'), findsOneWidget);
      expect(
        find.text('Two-step equations \u00b7 10:00 \u00b7 Not watched yet'),
        findsOneWidget,
      );
      expect(find.textContaining('Linear Equations \u00b7'), findsNothing);
    });

    testWidgets('passed without a next topic shows the back icon', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(quiz: const QuizAvailable(bestScorePct: 90, passed: true)),
      );
      expect(
        find.descendant(
          of: loadingButton('Back to course'),
          matching: find.byIcon(AppIcons.back),
        ),
        findsOneWidget,
      );
    });

    testWidgets('lead sentences end with a full stop, summaries do not', (
      tester,
    ) async {
      await pumpTopic(tester, midwayTopic());
      expect(
        find.text('Answer 6 more questions to finish this step.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(find.text('2 videos \u00b7 18 min'), findsOneWidget);
      expect(find.text('Finish practice first'), findsNWidgets(2));
    });

    testWidgets('the current card has a background fill and a 2px border', (
      tester,
    ) async {
      await pumpTopic(tester, midwayTopic());
      final context = tester.element(find.byType(Scaffold));
      final colors = Theme.of(context).extension<AppColors>()!;
      final card = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.border != null && d.color == colors.background);
      expect(card, hasLength(1));
      final side = (card.single.border! as Border).top;
      expect(side.width, AppStroke.strong);
      expect(side.color, colors.brandLine);
    });

    testWidgets('done rail segments use the rail colour, not green', (
      tester,
    ) async {
      await pumpTopic(tester, midwayTopic());
      final context = tester.element(find.byType(Scaffold));
      final colors = Theme.of(context).extension<AppColors>()!;
      final rails = tester
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .where((b) => b.color == colors.rail);
      expect(rails, hasLength(2));
      expect(
        tester
            .widgetList<ColoredBox>(find.byType(ColoredBox))
            .where((b) => b.color == colors.correctLine),
        isEmpty,
      );
    });

    testWidgets('a locked badge is inkTertiary with a background glyph', (
      tester,
    ) async {
      await pumpTopic(tester, midwayTopic());
      final context = tester.element(find.byType(Scaffold));
      final colors = Theme.of(context).extension<AppColors>()!;
      final badges = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where(
            (d) => d.shape == BoxShape.circle && d.color == colors.inkTertiary,
          );
      expect(badges, hasLength(2));
      expect((badges.first.border! as Border).top.color, colors.background);
      final glyph = tester.widget<Icon>(find.byIcon(AppIcons.locked).first);
      expect(glyph.color, colors.background);
    });

    testWidgets('a practice card keeps 16px between the bar and the button', (
      tester,
    ) async {
      await pumpTopic(tester, midwayTopic());
      final bar = tester.getRect(find.byType(AppProgress));
      final button = tester.getRect(loadingButton('Continue practice'));
      expect(button.top - bar.bottom, AppSpace.s4);
    });

    testWidgets('waiting quiz card: instruction in ink, scores secondary', (
      tester,
    ) async {
      await pumpTopic(
        tester,
        buildTopic(
          quiz: QuizCooldown(
            availableAt: DateTime(2026, 10, 18, 12, 30),
            bestScorePct: 60,
          ),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      final colors = Theme.of(context).extension<AppColors>()!;
      Color? colorOf(Finder f) => tester.widget<Text>(f).style?.color;
      expect(
        colorOf(find.textContaining('You can retake the quiz after')),
        colors.ink,
      );
      expect(colorOf(find.text('Pass mark 75%')), colors.inkSecondary);
      expect(colorOf(find.text('Best score 60%')), colors.inkSecondary);
    });

    testWidgets('the title is larger from the expanded width', (tester) async {
      Future<double?> titleSize(double width) async {
        await pumpTopic(tester, midwayTopic(), width: width);
        return tester
            .widget<Text>(find.text('Linear Equations'))
            .style
            ?.fontSize;
      }

      expect(await titleSize(360), AppType.pageTitle.fontSize);
      expect(await titleSize(1280), AppType.pageTitleDesktop.fontSize);
    });
  });
}
