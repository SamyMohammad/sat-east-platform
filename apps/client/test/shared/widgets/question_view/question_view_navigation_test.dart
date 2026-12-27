import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/math_render/math_text.dart';
import 'package:sat_east_client/core/router/student_page.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/shared/widgets/choice_tile.dart';
import 'package:sat_east_client/shared/widgets/question_view/answer_state.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/exam_bar.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_footer.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_header.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_scroll.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/worked_example.dart';
import 'package:sat_east_client/shared/widgets/question_view/practice_feedback.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_data.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view_mode.dart';

const _question = QuestionData(
  id: 'q1',
  label: 'Preview',
  stemMd: 'Solve x.',
  kind: McqKind([
    ChoiceData(label: 'A', md: 'One'),
    ChoiceData(label: 'B', md: 'Two'),
  ]),
);

void main() {
  testWidgets(
    'F-4: only the new question owns desktop scrolling',
    (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 500);
      addTearDown(tester.view.reset);
      final index = ValueNotifier(0);
      addTearDown(index.dispose);
      late final GoRouter router;
      router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, state) => StudentPage(
              router: router,
              pageKey: state.pageKey,
              blocked: () => false,
              child: Scaffold(
                body: ValueListenableBuilder(
                  valueListenable: index,
                  builder: (_, current, _) => QuestionView(
                    title: 'Preview',
                    question: QuestionData(
                      id: 'q$current',
                      label: 'Question ${current + 1}',
                      stemMd: List.filled(30, 'Solve x.').join('\n\n'),
                      kind: _question.kind,
                    ),
                    mode: HomeworkMode(
                      title: 'Preview',
                      index: current,
                      total: 2,
                      saveStatus: SaveStatus.saved,
                    ),
                    answer: const AnswerState(selected: 'B'),
                    onNext: current == 0 ? () => index.value++ : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(routerConfig: router, theme: AppTheme.light()),
      );
      await tester.pumpAndSettle();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      Finder bodyFor(String id) => find.byWidgetPredicate(
        (widget) => widget is QuestionScroll && widget.key == ValueKey(id),
      );
      expect(bodyFor('q0'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(bodyFor('q0'), findsNothing);
      final body = bodyFor('q1');
      expect(body, findsOneWidget);
      final scrollable = find.descendant(
        of: body,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable).position;
      final primary = PrimaryScrollController.of(
        tester.element(find.byType(QuestionView)),
      );
      expect(primary.positions, [position]);
      expect(position.pixels, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pump(const Duration(milliseconds: 16));
      final point = tester.getCenter(body);
      await mouse.addPointer(location: point);
      await mouse.moveTo(point);
      await tester.pump(const Duration(milliseconds: 130));
      expect(position.pixels, greaterThan(0));
      expect(tester.takeException(), isNull);

      Future<void> scrollBy(double delta) => tester.sendEventToBinding(
        PointerScrollEvent(
          position: point,
          scrollDelta: Offset(0, delta),
        ),
      );
      await scrollBy(-80);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      expect(primary.positions, [position]);
      final before = position.pixels;
      await scrollBy(80);
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(before));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  for (final width in [360.0, 1280.0]) {
    for (final mode in <QuestionViewMode>[
      const PracticeMode(
        feedback: Correct(explanationMd: 'Because two.'),
        rep: 1,
        repTarget: 1,
      ),
      const HomeworkMode(
        title: 'Homework',
        index: 0,
        total: 2,
        saveStatus: SaveStatus.saved,
      ),
      const QuizMode(
        title: 'Quiz',
        index: 0,
        total: 2,
        remaining: Duration(minutes: 4),
        timeBudget: Duration(minutes: 5),
        warnAt: Duration(minutes: 1),
      ),
    ]) {
      testWidgets('F-4: navigation hidden for ${mode.runtimeType} at $width', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 1000);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: QuestionView(
                title: 'Preview',
                question: _question,
                mode: mode,
                answer: const AnswerState(selected: 'B'),
                showNavigation: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Rep '), findsNothing);
        expect(find.text('Next'), findsNothing);
        expect(find.byTooltip('Back to topic'), findsNothing);
        expect(find.byType(QuestionHeader), findsNothing);
        expect(find.byType(ExamBar), findsNothing);
        expect(find.byType(QuestionFooter), findsNothing);
        expect(find.byType(ChoiceTile), findsNWidgets(2));
        expect(
          find.byWidgetPredicate(
            (w) => w is MathText && w.source == 'Solve x.',
          ),
          findsOneWidget,
        );
        if (mode is PracticeMode) {
          expect(
            tester.widget<WorkedExample>(find.byType(WorkedExample)).md,
            'Because two.',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
