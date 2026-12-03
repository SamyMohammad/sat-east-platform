@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:sat_east_client/core/attempts/skill_result.dart';
import 'package:sat_east_client/features/practice/presentation/widgets/practice_summary.dart';
import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';
import 'package:sat_east_client/features/quiz/presentation/screens/quiz_result_screen.dart';
import 'package:sat_east_client/shared/widgets/unlock_celebration.dart';

import 'feature_golden_harness.dart';

const _skills = [
  SkillResult(
    code: 'ALG.SUB',
    name: 'Solving by substitution',
    correct: 5,
    total: 5,
  ),
  SkillResult(
    code: 'ALG.ELI',
    name: 'Solving by elimination',
    correct: 3,
    total: 4,
  ),
  SkillResult(
    code: 'ALG.WP',
    name: 'Word problems with systems',
    correct: 1,
    total: 3,
  ),
];

QuizReport _report({
  required bool passed,
  ({String id, String title})? nextTopic,
}) => QuizReport(
  attemptId: 'a1',
  scoreRaw: passed ? 9 : 8,
  scoreTotal: 12,
  scorePct: passed ? 75 : 66.67,
  passMark: 75,
  passed: passed,
  nextTopic: nextTopic,
  retakeAt: null,
  skills: _skills,
);

const ({String id, String title}) _next = (id: 't2', title: 'Quadratics');
const _topicTitle = '2.3 Systems of linear equations';

QuizReport _reportFor(String state) => switch (state) {
  'pass' => _report(passed: true, nextTopic: _next),
  'pass_no_next' => _report(passed: true),
  _ => _report(passed: false),
};

Future<void> _loadUnlock(WidgetTester tester) async {
  // Load the Lottie composition (real asset IO) before pumping.
  await tester.runAsync(() => AssetLottie(UnlockCelebration.asset).load());
}

void main() {
  for (final width in [360.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      for (final state in [
        'pass',
        'pass_no_next',
        'fail',
        'practice_summary',
      ]) {
        final name =
            'quiz_practice_${state}_${brightness.name}_${width.toInt()}';
        testWidgets('PRC-03: golden $name', (tester) async {
          if (state.startsWith('pass')) await _loadUnlock(tester);
          await expectFeatureGolden(
            tester,
            name: name,
            width: width,
            // Pass is taller than the viewport: capture tip and actions.
            height: state.startsWith('pass') ? 1200 : 800,
            brightness: brightness,
            location: '/result',
            child: Scaffold(
              body: state == 'practice_summary'
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: PracticeSummaryView(
                        correctFirstTry: 2,
                        total: 3,
                        onPracticeMore: () {},
                        onBack: () {},
                        onBackToTopic: () {},
                      ),
                    )
                  : QuizResultScreen(
                      topicId: 't1',
                      report: _reportFor(state),
                      topicTitle: _topicTitle,
                    ),
            ),
          );
          if (state == 'practice_summary') {
            expect(find.text('2 / 3'), findsOneWidget);
            expect(
              find.text('You got 2 of 3 right on the first try.'),
              findsOneWidget,
            );
            final primary = tester.getRect(find.byType(FilledButton));
            final topic = tester.getRect(find.byType(OutlinedButton).first);
            final course = tester.getRect(find.byType(OutlinedButton).last);
            expect(topic.width, course.width);
            if (width < 600) {
              expect(topic.width, primary.width);
              expect(course.top, greaterThan(topic.bottom));
            } else {
              expect(topic.top, course.top);
              expect(topic.left, primary.left);
              expect(course.right, primary.right);
            }
          }
        });
      }
    }
  }

  testWidgets('LRN-03: golden quiz_practice_pass_light_360_text2x', (
    tester,
  ) async {
    await _loadUnlock(tester);
    await expectFeatureGolden(
      tester,
      name: 'quiz_practice_pass_light_360_text2x',
      width: 360,
      height: 2000,
      brightness: Brightness.light,
      textScale: 2,
      location: '/result',
      child: Scaffold(
        body: QuizResultScreen(
          topicId: 't1',
          report: _reportFor('pass'),
          topicTitle: _topicTitle,
        ),
      ),
    );
  });
}
