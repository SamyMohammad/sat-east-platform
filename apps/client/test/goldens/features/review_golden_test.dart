@Tags(['golden'])
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/practice/domain/entities/practice.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_cubit.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_state.dart';
import 'package:sat_east_client/features/practice/presentation/screens/review_screen.dart';
import 'package:sat_east_client/shared/widgets/question_view/rep_outcome.dart';

import 'feature_golden_harness.dart';

class _Cubit extends MockCubit<PracticeState> implements PracticeCubit {}

PracticeQuestion _question(int i) => PracticeQuestion(
  id: 'r$i',
  kind: PracticeKind.mcq,
  difficulty: 'M',
  stemMd: r'What value of \(x\) satisfies \(3x + 5 = 20\)?',
  choices: const [
    PracticeChoice('A', '3'),
    PracticeChoice('B', '5'),
    PracticeChoice('C', '8'),
    PracticeChoice('D', '15'),
  ],
);

/// Resumed: three questions were finished before leaving, one since.
final _resumed = PracticeInProgress(
  set: PracticeSet(
    attemptId: 'a1',
    repTarget: 8,
    questions: [for (var i = 1; i <= 8; i++) _question(i)],
    answered: const {'r1', 'r2', 'r3'},
  ),
  index: 4,
  selected: 'B',
  outcomes: const [
    RepOutcome.answeredEarlier,
    RepOutcome.answeredEarlier,
    RepOutcome.answeredEarlier,
    RepOutcome.firstTry,
    null,
    null,
    null,
    null,
  ],
);

void main() {
  for (final (name, state) in <(String, PracticeState)>[
    ('resumed', _resumed),
    ('summary', const PracticeSummary(correctFirstTry: 1, total: 8)),
  ]) {
    for (final width in [360.0, 1280.0]) {
      for (final brightness in Brightness.values) {
        final golden = 'review_${name}_${brightness.name}_${width.toInt()}';
        testWidgets('LRN-04: golden $golden', (tester) async {
          final cubit = _Cubit();
          whenListen(
            cubit,
            const Stream<PracticeState>.empty(),
            initialState: state,
          );
          await expectFeatureGolden(
            tester,
            name: golden,
            width: width,
            brightness: brightness,
            location: '/courses/topics/t1/review',
            child: BlocProvider<PracticeCubit>.value(
              value: cubit,
              child: const Scaffold(
                body: ReviewView(topicId: 't1', title: 'Linear equations'),
              ),
            ),
          );
        });
      }
    }
  }
}
