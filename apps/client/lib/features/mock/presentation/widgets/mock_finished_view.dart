import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_entities.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_page_column.dart';
import 'package:sat_east_client/shared/widgets/app_progress.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The finished run: estimated range, route, correct answers per module and
/// the per-domain breakdown. The server computes all of it.
class MockFinishedView extends StatelessWidget {
  const MockFinishedView({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<MockExamCubit, MockExamState>(
        buildWhen: (_, next) => next is MockExamFinished,
        builder: (context, state) {
          if (state is! MockExamFinished) return const SizedBox.shrink();
          final result = state.result;
          final error = state.resultError;
          if (error != null) {
            return ErrorRetry(
              title: MockCopy.errorTitle(error.code),
              message: MockCopy.errorBody(error.code),
              onRetry: () =>
                  unawaited(context.read<MockExamCubit>().retryResult()),
              secondaryLabel: MockCopy.backToHub,
              onSecondary: () => context.go(AppRoutes.mockExams),
            );
          }
          if (result == null) {
            return const MockPageColumn(
              children: [AppSkeleton(label: MockCopy.resultLoading)],
            );
          }
          return _Result(result: result);
        },
      );
}

class _Result extends StatelessWidget {
  const _Result({required this.result});

  final MockResult result;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.appColors;
    final low = result.estLow;
    final high = result.estHigh;
    return MockPageColumn(
      children: [
        Text(MockCopy.finishedTitle, style: text.headlineSmall),
        if (low != null && high != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s1,
            children: [
              Text(MockCopy.estimatedScore, style: text.labelLarge),
              Text(
                MockCopy.scoreRange(low, high),
                style: AppType.numeralLarge.copyWith(color: colors.ink),
              ),
            ],
          )
        else
          Text(MockCopy.rangeUnavailable, style: text.bodyLarge),
        Text(MockCopy.routeLabel(result.route), style: text.bodyLarge),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s1,
          children: [
            Text(
              MockCopy.moduleCorrect(1, result.rawM1),
              style: text.titleMedium,
            ),
            Text(
              MockCopy.moduleCorrect(2, result.rawM2),
              style: text.titleMedium,
            ),
          ],
        ),
        if (result.domains.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s3,
            children: [
              Text(MockCopy.domainHeading, style: text.titleMedium),
              for (final domain in result.domains)
                AppProgress(
                  label: domain.domain,
                  value: domain.total == 0 ? 0 : domain.correct / domain.total,
                  valueLabel: '${domain.correct} / ${domain.total}',
                ),
            ],
          ),
        Text(
          MockCopy.estimateNote,
          style: text.bodyMedium?.copyWith(color: colors.inkSecondary),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: LoadingButton(
            label: MockCopy.backToHub,
            onPressed: () => context.go(AppRoutes.mockExams),
          ),
        ),
      ],
    );
  }
}
