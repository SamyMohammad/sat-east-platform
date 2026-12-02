@Tags(['golden'])
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/shared/widgets/question_view/answer_state.dart';
import 'package:sat_east_client/shared/widgets/question_view/practice_feedback.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_data.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view_mode.dart';
import 'package:sat_east_client/shared/widgets/question_view/rep_outcome.dart';

import '../full_viewport_harness.dart';

class _MockSecureScreenCubit extends MockCubit<SecureScreenState>
    implements SecureScreenCubit {}

const _question = QuestionData(
  id: 'q7',
  label: '4.2 · Ex 7',
  stemMd: r'Solve for \(x\): \(3x - 7 = 29\)',
  kind: McqKind([
    ChoiceData(label: 'A', md: r'\(x = 7\)'),
    ChoiceData(label: 'B', md: r'\(x = 12\)'),
    ChoiceData(label: 'C', md: r'\(x = \frac{22}{3}\)'),
    ChoiceData(label: 'D', md: r'\(x = 36\)'),
  ]),
  difficulty: QuestionDifficulty.easy,
  skill: 'Linear equations',
);

Widget _protectedView(SecureScreenState state) {
  final cubit = _MockSecureScreenCubit();
  whenListen(
    cubit,
    const Stream<SecureScreenState>.empty(),
    initialState: state,
  );
  return SecureScreenScope(
    cubit: cubit,
    child: Scaffold(
      body: QuestionView(
        title: 'Linear equations',
        question: _question,
        mode: const PracticeMode(
          feedback: Idle(),
          rep: 7,
          repTarget: 10,
          noteAuthor: 'A. Elmenshawy',
          outcomes: [RepOutcome.firstTry, RepOutcome.missed],
        ),
        answer: const AnswerState(),
        onBack: () {},
        onSelect: (_) {},
        onEliminate: (_) {},
        onRestore: (_) {},
        onCheck: () {},
        onNext: () {},
      ),
    ),
  );
}

const _watermarked = SecureScreenState(
  enabled: true,
  watermark: 'Sara Ali · ABCDEF',
);
const _obscured = SecureScreenState(
  enabled: true,
  obscured: true,
  watermark: 'Sara Ali · ABCDEF',
);

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [360.0, 1280.0]) {
      final suffix =
          '${width.toInt()}${brightness == Brightness.dark ? '_dark' : ''}';
      testWidgets('SEC-05: golden qv_watermark_$suffix', (tester) async {
        await expectViewportGolden(
          tester,
          name: 'qv_watermark_$suffix',
          brightness: brightness,
          width: width,
          height: 800,
          child: _protectedView(_watermarked),
        );
      });
      testWidgets('SEC-05: golden qv_obscured_$suffix', (tester) async {
        await expectViewportGolden(
          tester,
          name: 'qv_obscured_$suffix',
          brightness: brightness,
          width: width,
          height: 800,
          child: _protectedView(_obscured),
        );
      });
    }
  }
}
