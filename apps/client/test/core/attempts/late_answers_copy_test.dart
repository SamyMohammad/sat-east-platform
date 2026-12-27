import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/attempts/late_answers.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_copy.dart';

void main() {
  test('MCK-01: nothing is said when every answer arrived', () {
    expect(LearningCopy.lateAnswers(LateAnswers.none), isNull);
  });

  test('MCK-01: unconfirmed answers and changes are counted together', () {
    expect(
      LearningCopy.lateAnswers(
        const LateAnswers(saved: 5, notArrived: 2, outdated: 1),
      ),
      'We could not confirm 3 answers before time ran out.',
    );
  });

  test('MCK-01: one unconfirmed answer is singular and names no cause', () {
    expect(
      LearningCopy.lateAnswers(const LateAnswers(saved: 5, outdated: 1)),
      'We could not confirm 1 answer before time ran out.',
    );
  });

  test('MCK-01: a mark-only change that was dropped is not an answer', () {
    expect(
      LateAnswers.from(
        accepted: const {'q1': 'A'},
        local: const {'q1': 'A'},
        unaccepted: const {'q1', 'q2'},
      ),
      LateAnswers.none,
    );
  });

  for (final (pct, shown) in [
    (58.33, '58%'),
    (75.0, '75%'),
    (69.5, '69.5%'),
    (69.4, '69%'),
  ]) {
    test('PRC-03: score $pct reads $shown at pass mark 70', () {
      expect(QuizCopy.percent(pct, 70), shown);
    });
  }
}
