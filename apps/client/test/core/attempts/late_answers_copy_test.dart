import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/attempts/late_answers.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_copy.dart';

void main() {
  test('MCK-01: nothing is said when every answer arrived', () {
    expect(LearningCopy.lateAnswers(LateAnswers.none), isNull);
  });

  test('MCK-01: saved and missing answers are counted', () {
    expect(
      LearningCopy.lateAnswers(const LateAnswers(saved: 5, notArrived: 2)),
      '5 of your 7 answers were saved. 2 did not reach us before time ran out '
      'because the connection dropped.',
    );
  });

  test('MCK-01: a late change says the earlier answer counts', () {
    expect(
      LearningCopy.lateAnswers(const LateAnswers(saved: 5, outdated: 1)),
      '1 change did not reach us before time ran out because the connection '
      'dropped, so your earlier answer counts.',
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
