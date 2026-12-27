import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_module_view.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_reference_sheet.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/exam_bar.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_navigator.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/submit_dialog.dart';

/// End-of-module review: every question's status, a way back to any of them,
/// and the one place a module is submitted by hand. The exam bar (clock and
/// reference sheet) stays on top; the clock keeps running while reviewing.
class MockReviewPage extends StatelessWidget {
  const MockReviewPage({super.key});

  @override
  // Takes the focus the module view held, so Esc still reaches the reference
  // panel's host.
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    skipTraversal: true,
    child: Column(
      children: [
        const _ReviewBar(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(child: _ReviewBody()),
              ?MockReferenceHost.panelOf(context),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ReviewBar extends StatelessWidget {
  const _ReviewBar();

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<MockExamCubit, MockExamState>(
        buildWhen: (_, next) => next is MockExamModule,
        builder: (context, state) {
          if (state is! MockExamModule) return const SizedBox.shrink();
          final module = state.module;
          final warnAt = Duration(seconds: module.warnS);
          return LayoutBuilder(
            builder: (context, constraints) => ExamBar(
              title: module.title,
              shortTitle: module.title,
              subtitle: '${module.questions.length} questions',
              remaining: state.remaining,
              timeBudget: Duration(seconds: module.timeLimitS),
              warning: state.remaining <= warnAt,
              timerHidden: state.timerHidden,
              compact:
                  AppLayout.forWidth(constraints.maxWidth) == AppLayout.compact,
              onToggleTimer: context.read<MockExamCubit>().toggleTimer,
              trailing: const MockReferenceButton(),
              leaveLabel: MockCopy.leaveButton,
              onLeave: state.submitting
                  ? null
                  : () => context.go(AppRoutes.mockExams),
            ),
          );
        },
      );
}

class _ReviewBody extends StatelessWidget {
  const _ReviewBody();

  /// The clock ticks every second; only these fields change the page.
  static bool _changed(MockExamState previous, MockExamState next) =>
      next is MockExamModule &&
      (previous is! MockExamModule ||
          previous.answers != next.answers ||
          previous.marked != next.marked ||
          previous.index != next.index ||
          previous.submitting != next.submitting ||
          (previous.remaining <= Duration.zero) !=
              (next.remaining <= Duration.zero));

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<MockExamCubit, MockExamState>(
        buildWhen: _changed,
        builder: (context, state) {
          if (state is! MockExamModule) return const SizedBox.shrink();
          final cubit = context.read<MockExamCubit>();
          final module = state.module;
          final total = module.questions.length;
          final answered = mockAnsweredIndices(state);
          final marked = {
            for (var i = 0; i < total; i++)
              if (state.marked.contains(module.questions[i].id)) i,
          };
          final busy = state.submitting;
          final timeUp = state.remaining <= Duration.zero;
          final text = Theme.of(context).textTheme;
          final compact =
              AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
              AppLayout.compact;
          final label = MockCopy.submitModuleN(module.moduleNo);

          void jump(int i) {
            cubit
              ..goTo(i)
              ..closeReview();
          }

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.readingColumn,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpace.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.s4,
                  children: [
                    Text(
                      MockCopy.reviewTitle(module.moduleNo),
                      style: text.headlineSmall,
                    ),
                    Text(
                      MockCopy.answeredOf(answered.length, total),
                      style: text.titleMedium,
                    ),
                    Text(MockCopy.reviewIntro, style: text.bodyLarge),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: QuestionNavigatorGrid(
                        total: total,
                        index: state.index,
                        answered: answered,
                        marked: marked,
                        columns: compact ? 6 : 10,
                        onJumpTo: busy || timeUp ? null : jump,
                      ),
                    ),
                    const NavigatorLegend(),
                    Wrap(
                      spacing: AppSpace.s3,
                      runSpacing: AppSpace.s3,
                      children: [
                        LoadingButton(
                          label: MockCopy.backToQuestions,
                          variant: AppButtonVariant.secondary,
                          onPressed: busy || timeUp ? null : cubit.closeReview,
                        ),
                        LoadingButton(
                          label: label,
                          // Once time is up the cubit submits on its own.
                          onPressed: busy || timeUp
                              ? null
                              : () => unawaited(
                                  showSubmitConfirmDialog(
                                    context,
                                    title: '$label?',
                                    body: MockCopy.confirmBody(
                                      total - answered.length,
                                    ),
                                    confirmLabel: label,
                                    total: total,
                                    answered: answered,
                                    onSubmit: () =>
                                        unawaited(cubit.submitModule()),
                                    onJumpTo: jump,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}
