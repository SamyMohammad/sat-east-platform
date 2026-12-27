import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/attempts/late_answers.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';

/// Save / submit status above a running module (modelled on the quiz).
class MockNotices extends StatelessWidget {
  const MockNotices({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocSelector<
        MockExamCubit,
        MockExamState,
        (String?, bool, bool, LateAnswers, int)
      >(
        selector: (state) => switch (state) {
          MockExamModule(
            :final saveError,
            :final submitError,
            :final submitting,
            :final lost,
            :final lostModuleNo,
          ) =>
            (
              saveError?.code,
              submitError != null,
              submitting,
              lost,
              lostModuleNo,
            ),
          _ => (null, false, false, LateAnswers.none, 1),
        },
        builder: (context, flags) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (LearningCopy.lateAnswers(flags.$4) case final line?)
              AppBanner(
                message: MockCopy.inModule(flags.$5, line),
                kind: AppBannerKind.warning,
              ),
            if (flags.$1 != null)
              AppBanner(
                message: flags.$1 == ErrorCodes.invalidInput
                    ? MockCopy.saveStopped
                    : MockCopy.notSaved,
                kind: AppBannerKind.offline,
              ),
            if (flags.$2 && !flags.$3)
              AppBanner(
                message: MockCopy.submitError,
                kind: AppBannerKind.error,
                actionLabel: MockCopy.retrySubmit,
                onAction: () =>
                    unawaited(context.read<MockExamCubit>().submitModule()),
              ),
            if (flags.$3) ...[
              const AppBanner(message: MockCopy.submitting),
              TickerMode(
                enabled: !AppMotion.reduced(context),
                child: LinearProgressIndicator(
                  value: AppMotion.reduced(context) ? 1 : null,
                  minHeight: AppSize.progressThickness,
                  color: context.appColors.brand,
                  backgroundColor: context.appColors.line,
                ),
              ),
            ],
          ],
        ),
      );
}
