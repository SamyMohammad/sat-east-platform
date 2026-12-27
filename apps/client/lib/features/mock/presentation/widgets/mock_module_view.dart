import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/attempts/attempt_question.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_reference_sheet.dart';
import 'package:sat_east_client/shared/widgets/question_view/answer_state.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_data.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view_mode.dart';

/// Indices of the questions with a non-blank answer.
Set<int> mockAnsweredIndices(MockExamModule state) => {
  for (var i = 0; i < state.module.questions.length; i++)
    if (state.answers[state.module.questions[i].id]?.trim().isNotEmpty ?? false)
      i,
};

/// The running module in the shared [QuestionView] (quiz mode). The "Submit
/// module" action opens the module review instead of submitting.
class MockModuleView extends StatelessWidget {
  const MockModuleView({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<MockExamCubit, MockExamState>(
        buildWhen: (_, next) => next is MockExamModule,
        builder: (context, state) {
          if (state is! MockExamModule) return const SizedBox.shrink();
          final cubit = context.read<MockExamCubit>();
          final module = state.module;
          final question = module.questions[state.index];
          final busy = state.submitting;
          return AbsorbPointer(
            absorbing: busy,
            child: QuestionView(
              title: module.title,
              question: QuestionData(
                id: question.id,
                label: MockCopy.question(state.index),
                stemMd: question.stemMd,
                kind: switch (question.kind) {
                  AttemptKind.mcq => McqKind([
                    for (final choice in question.choices)
                      ChoiceData(label: choice.label, md: choice.bodyMd),
                  ]),
                  AttemptKind.spr => const SprKind(),
                },
                // Mock questions carry no difficulty (the server hides it).
              ),
              mode: QuizMode(
                title: module.title,
                index: state.index,
                total: module.questions.length,
                remaining: state.remaining,
                timeBudget: Duration(seconds: module.timeLimitS),
                warnAt: Duration(seconds: module.warnS),
                timerHidden: state.timerHidden,
                answered: mockAnsweredIndices(state),
                marked: {
                  for (var i = 0; i < module.questions.length; i++)
                    if (state.marked.contains(module.questions[i].id)) i,
                },
              ),
              answer: AnswerState(
                selected: question.kind == AttemptKind.mcq
                    ? state.answers[question.id]
                    : null,
                sprText: question.kind == AttemptKind.spr
                    ? state.answers[question.id] ?? ''
                    : '',
                marked: state.marked.contains(question.id),
                eliminated: state.eliminated[question.id] ?? const {},
              ),
              submitLabel: MockCopy.submitModuleN(module.moduleNo),
              onBack: busy ? null : () => context.go(AppRoutes.mockExams),
              leaveLabel: MockCopy.leaveButton,
              onSelect: busy ? null : cubit.select,
              onSprChanged: busy ? null : cubit.sprChanged,
              onMark: busy ? null : cubit.toggleMark,
              onEliminate: busy ? null : cubit.toggleEliminate,
              onRestore: busy ? null : cubit.toggleEliminate,
              onJumpTo: busy ? null : cubit.goTo,
              onNext: busy ? null : cubit.next,
              onPrev: busy ? null : cubit.prev,
              onToggleTimer: cubit.toggleTimer,
              onReview: busy ? null : cubit.openReview,
              examBarTrailing: const MockReferenceButton(),
              sidePanel: MockReferenceHost.panelOf(context),
            ),
          );
        },
      );
}
