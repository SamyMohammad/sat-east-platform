import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/attempts/skill_result.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';
import 'package:sat_east_client/features/quiz/presentation/screens/quiz_result_screen.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/band_surface.dart';
import 'package:sat_east_client/shared/widgets/growing_bar.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/rising_curve_progress.dart';
import 'package:sat_east_client/shared/widgets/unlock_celebration.dart';

const _skills = [
  SkillResult(code: 'SUB', name: 'Substitution', correct: 5, total: 5),
  SkillResult(code: 'ELI', name: 'Elimination', correct: 3, total: 4),
  SkillResult(code: 'WP', name: 'Word problems', correct: 1, total: 3),
];

const _pass = QuizReport(
  attemptId: 'a1',
  scoreRaw: 9,
  scoreTotal: 12,
  scorePct: 75,
  passMark: 75,
  passed: true,
  nextTopic: (id: 't2', title: 'Quadratics'),
  retakeAt: null,
  skills: _skills,
);

const _fail = QuizReport(
  attemptId: 'a1',
  scoreRaw: 8,
  scoreTotal: 12,
  scorePct: 66.67,
  passMark: 75,
  passed: false,
  nextTopic: null,
  retakeAt: null,
  skills: _skills,
);

QuizReport _passWith({
  ({String id, String title})? nextTopic,
  bool nextNeedsAccess = false,
  List<SkillResult> skills = _skills,
}) => QuizReport(
  attemptId: _pass.attemptId,
  scoreRaw: _pass.scoreRaw,
  scoreTotal: _pass.scoreTotal,
  scorePct: _pass.scorePct,
  passMark: _pass.passMark,
  passed: true,
  nextTopic: nextTopic,
  retakeAt: null,
  skills: skills,
  nextNeedsAccess: nextNeedsAccess,
);

Future<void> _pump(
  WidgetTester tester,
  QuizReport report, {
  String? topicTitle = '2.3 Systems of linear equations',
  double width = 360,
  bool accessApp = false,
  double height = 900,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(
        body: QuizResultScreen(
          topicId: 't1',
          report: report,
          topicTitle: topicTitle,
          accessApp: accessApp,
        ),
      ),
    ),
  );
  await tester.pump();
}

const _tip = 'One thing to tighten: Word problems. Practise this skill next.';

void main() {
  group('LRN-03: quiz pass', () {
    testWidgets('band, unlock moment and heading with the topic title', (
      tester,
    ) async {
      await _pump(tester, _pass);
      expect(find.byType(BandSurface), findsOneWidget);
      expect(find.byType(UnlockCelebration), findsOneWidget);
      expect(
        find.text('You passed 2.3 Systems of linear equations'),
        findsOneWidget,
      );
      expect(find.byType(AppIllustration), findsNothing);
    });

    testWidgets('next topic open line sits below the heading', (tester) async {
      await _pump(tester, _pass);
      final open = find.text('Quadratics is open');
      expect(open, findsOneWidget);
      expect(
        tester.getTopLeft(open).dy,
        greaterThan(
          tester
              .getTopLeft(
                find.text('You passed 2.3 Systems of linear equations'),
              )
              .dy,
        ),
      );
    });

    testWidgets('no next topic hides the open line', (tester) async {
      await _pump(tester, _passWith());
      expect(find.textContaining('is open'), findsNothing);
      expect(find.text('Back to course'), findsOneWidget);
    });

    testWidgets('no next topic shows the static curve, not the unlock', (
      tester,
    ) async {
      await _pump(tester, _passWith());
      expect(find.byType(UnlockCelebration), findsNothing);
      expect(find.byType(RisingCurveProgress), findsOneWidget);
    });

    testWidgets('next topic needing access shows the static curve', (
      tester,
    ) async {
      await _pump(
        tester,
        _passWith(
          nextTopic: (id: 't2', title: 'Quadratics'),
          nextNeedsAccess: true,
        ),
      );
      expect(find.byType(UnlockCelebration), findsNothing);
      expect(find.byType(RisingCurveProgress), findsOneWidget);
    });

    testWidgets('open next topic shows the unlock, not the curve', (
      tester,
    ) async {
      await _pump(tester, _pass);
      expect(find.byType(UnlockCelebration), findsOneWidget);
      expect(find.byType(RisingCurveProgress), findsNothing);
    });

    testWidgets('next topic needing access hides the open line', (
      tester,
    ) async {
      await _pump(
        tester,
        _passWith(
          nextTopic: (id: 't2', title: 'Quadratics'),
          nextNeedsAccess: true,
        ),
      );
      expect(find.textContaining('is open'), findsNothing);
      expect(find.text('Enter activation code'), findsOneWidget);
    });

    testWidgets(
      'ACC-02: access app next topic needing access has no activation',
      (
        tester,
      ) async {
        await _pump(
          tester,
          _passWith(
            nextTopic: (id: 't2', title: 'Quadratics'),
            nextNeedsAccess: true,
          ),
          accessApp: true,
        );
        expect(find.text('Enter activation code'), findsNothing);
        expect(find.textContaining('activation code'), findsNothing);
        expect(find.text('Not available on this account'), findsOneWidget);
        expect(find.text('Back to course'), findsOneWidget);
      },
    );

    testWidgets('missing topic title falls back to a generic heading', (
      tester,
    ) async {
      await _pump(tester, _pass, topicTitle: null);
      expect(find.text('You passed the quiz'), findsOneWidget);
    });

    testWidgets('score, status and the pass mark line', (tester) async {
      await _pump(tester, _pass);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('Quiz passed'), findsOneWidget);
      expect(find.text('9 of 12 correct · pass mark 75%'), findsOneWidget);
    });

    testWidgets('tip names the weakest skill', (tester) async {
      await _pump(tester, _pass);
      expect(find.text(_tip, findRichText: true), findsOneWidget);
    });

    testWidgets('tip hidden when every skill is perfect', (tester) async {
      await _pump(
        tester,
        _passWith(
          nextTopic: _pass.nextTopic,
          skills: const [
            SkillResult(code: 'A', name: 'Algebra', correct: 3, total: 3),
          ],
        ),
      );
      expect(
        find.textContaining('One thing to tighten', findRichText: true),
        findsNothing,
      );
    });

    testWidgets('tip hidden when there are no skills', (tester) async {
      await _pump(
        tester,
        _passWith(nextTopic: _pass.nextTopic, skills: const []),
      );
      expect(
        find.textContaining('One thing to tighten', findRichText: true),
        findsNothing,
      );
    });

    testWidgets('skill bars are coloured by standing, counts kept', (
      tester,
    ) async {
      await _pump(tester, _pass);
      final context = tester.element(find.byType(QuizResultScreen));
      final colors = context.appColors;
      final bars = tester.widgetList<GrowingBar>(find.byType(GrowingBar));
      expect(bars.map((bar) => bar.color), [
        colors.correct,
        colors.rail,
        colors.incorrect,
      ]);
      expect(find.text('5 of 5'), findsOneWidget);
      expect(find.text('3 of 4'), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);
    });

    testWidgets('fits 1280 without overflow', (tester) async {
      await _pump(tester, _pass, width: 1280);
      expect(tester.takeException(), isNull);
      expect(
        find.text('You passed 2.3 Systems of linear equations'),
        findsOneWidget,
      );
    });
  });

  group('LRN-03: quiz fail', () {
    testWidgets('calm: no band, no celebration, retry illustration', (
      tester,
    ) async {
      await _pump(tester, _fail);
      expect(find.byType(BandSurface), findsNothing);
      expect(find.byType(UnlockCelebration), findsNothing);
      expect(
        tester.widget<AppIllustration>(find.byType(AppIllustration)).name,
        AppIllustrationName.quizRetry,
      );
      expect(find.textContaining('You passed'), findsNothing);
    });

    testWidgets('keeps retake copy and polished score line', (tester) async {
      await _pump(tester, _fail);
      expect(find.text('67%'), findsOneWidget);
      expect(find.text('Quiz not passed'), findsOneWidget);
      expect(find.text('8 of 12 correct · pass mark 75%'), findsOneWidget);
      expect(
        find.text(
          'Return to the topic to check when you can retake the quiz.',
        ),
        findsOneWidget,
      );
      expect(find.text('Back to topic'), findsOneWidget);
      expect(
        find.textContaining('One thing to tighten', findRichText: true),
        findsNothing,
      );
    });
  });

  group('PRC-03: actions stay in view', () {
    for (final (name, report) in [('pass', _pass), ('fail', _fail)]) {
      testWidgets('short window, $name: no scrolling to the actions', (
        tester,
      ) async {
        await _pump(tester, report, width: 1280, height: 720);
        final primary = report.passed ? 'Next topic' : 'Review answers';
        final secondary = report.passed ? 'Review answers' : 'Back to topic';
        expect(find.text(primary).hitTestable(), findsOneWidget);
        expect(find.text(secondary).hitTestable(), findsOneWidget);
        expect(find.byType(AppIllustration), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the pass band is compact on a short window', (tester) async {
      await _pump(tester, _pass, width: 1280, height: 720);
      expect(
        tester.getSize(find.byType(BandSurface)).height,
        lessThanOrEqualTo(248),
      );
    });

    testWidgets('a fail puts Review answers first as primary', (tester) async {
      await _pump(tester, _fail);
      expect(
        tester.getTopLeft(find.text('Review answers')).dy,
        lessThan(tester.getTopLeft(find.text('Back to topic')).dy),
      );
      LoadingButton button(String label) => tester.widget<LoadingButton>(
        find.widgetWithText(LoadingButton, label),
      );
      expect(button('Review answers').variant, AppButtonVariant.primary);
      expect(button('Back to topic').variant, AppButtonVariant.secondary);
    });

    testWidgets('the actions sit above the skills', (tester) async {
      await _pump(tester, _pass);
      expect(
        tester.getTopLeft(find.text('Review answers')).dy,
        lessThan(tester.getTopLeft(find.text('By skill')).dy),
      );
    });

    testWidgets('the skill tip opens the topic practice', (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(
              body: QuizResultScreen(topicId: 't1', report: _pass),
            ),
          ),
          GoRoute(
            path: '/courses/topics/:id/practice',
            builder: (_, state) =>
                Text('practice ${state.pathParameters['id']}'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      );
      await tester.pumpAndSettle();
      final link = find.text('Practise this topic');
      await tester.ensureVisible(link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('practice t1'), findsOneWidget);
    });
  });
}
