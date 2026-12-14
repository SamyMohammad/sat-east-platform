import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:sat_east_client/core/attempts/review_question.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/shared/widgets/review_question_card.dart';

ReviewQuestion _question({
  String? myAnswer = 'A',
  bool isCorrect = false,
  String? key = 'B',
  String? explanationMd = 'Because it is B.',
}) => ReviewQuestion(
  id: 'q1',
  stemMd: 'Pick the letter.',
  choices: const [],
  myAnswer: myAnswer,
  isCorrect: isCorrect,
  timeMs: 100,
  key: key,
  explanationMd: explanationMd,
);

Future<void> _pump(
  WidgetTester tester,
  ReviewQuestion question, {
  required bool keysVisible,
  String label = 'Module 1 · Question 5',
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: SingleChildScrollView(
        child: ReviewQuestionCard(
          question: question,
          label: label,
          keysVisible: keysVisible,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('MCK-04: review_card_shows_the_given_label', (tester) async {
    await _pump(tester, _question(), keysVisible: true);
    expect(find.text('Module 1 · Question 5'), findsOneWidget);
  });

  testWidgets('MCK-04: review_card_unanswered_is_incorrect', (tester) async {
    await _pump(tester, _question(myAnswer: null), keysVisible: true);
    expect(find.text('Unanswered'), findsOneWidget);
    expect(find.text('Incorrect'), findsOneWidget);
  });

  testWidgets('MCK-04: review_card_shows_key_and_explanation_when_visible', (
    tester,
  ) async {
    await _pump(tester, _question(), keysVisible: true);
    expect(find.text('Correct answer'), findsOneWidget);
    expect(find.text('Explanation'), findsOneWidget);
  });

  testWidgets(
    'MCK-04: review_card_hides_key_and_explanation_when_not_visible',
    (tester) async {
      await _pump(tester, _question(), keysVisible: false);
      expect(find.text('Correct answer'), findsNothing);
      expect(find.text('Explanation'), findsNothing);
      expect(find.text('My answer'), findsOneWidget);
    },
  );
}
