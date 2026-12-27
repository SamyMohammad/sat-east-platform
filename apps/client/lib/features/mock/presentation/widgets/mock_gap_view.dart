import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/attempts/late_answers.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_page_column.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/exam_clock.dart';

/// The break between modules: a countdown and "Start module 2 now". Shows no
/// score or route (the server keeps those until the end).
class MockGapView extends StatelessWidget {
  const MockGapView({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // What of the last module never reached the server.
    final lost = context.select<MockExamCubit, LateAnswers>(
      (cubit) => switch (cubit.state) {
        MockExamGap(:final lost) => lost,
        _ => LateAnswers.none,
      },
    );
    return MockPageColumn(
      children: [
        Text(MockCopy.gapTitle(1), style: text.headlineSmall),
        if (LearningCopy.lateAnswers(lost) case final line?)
          AppBanner(message: line, kind: AppBannerKind.warning),
        Text(MockCopy.gapBody, style: text.bodyLarge),
        Text(MockCopy.gapCountdown, style: text.titleMedium),
        const _Countdown(),
        const _StartControls(),
      ],
    );
  }
}

/// The only part that rebuilds on every tick.
class _Countdown extends StatelessWidget {
  const _Countdown();

  @override
  Widget build(BuildContext context) =>
      BlocSelector<MockExamCubit, MockExamState, String>(
        selector: (state) =>
            state is MockExamGap ? formatClock(state.remaining) : '',
        builder: (context, clock) => Text(
          clock,
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
}

class _StartControls extends StatelessWidget {
  const _StartControls();

  @override
  Widget build(BuildContext context) =>
      BlocSelector<MockExamCubit, MockExamState, (bool, String?)>(
        selector: (state) => state is MockExamGap
            ? (state.startingModule2, state.error?.code)
            : (false, null),
        builder: (context, flags) {
          final cubit = context.read<MockExamCubit>();
          final code = flags.$2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s3,
            children: [
              if (code != null)
                AppBanner(
                  message: MockCopy.errorBody(code),
                  kind: AppBannerKind.error,
                  actionLabel: MockCopy.retry,
                  onAction: () => unawaited(cubit.startModule2()),
                ),
              LoadingButton(
                label: MockCopy.gapStart,
                isLoading: flags.$1,
                onPressed: flags.$1
                    ? null
                    : () => unawaited(cubit.startModule2()),
              ),
            ],
          );
        },
      );
}
