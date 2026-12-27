import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/attempts/late_answers.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_entities.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_report.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_page_column.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_progress.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/protected_content.dart';
import 'package:sat_east_client/shared/widgets/review_question_card.dart';
import 'package:sat_east_client/shared/widgets/skill_breakdown.dart';

/// The finished run: estimated range, route, correct answers per module and
/// the per-domain breakdown (all computed by the server), then the skills and
/// every question from `MockReportCubit`. A failed report load never hides
/// the score.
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
          return _Result(
            result: result,
            lost: state.lost,
            lostModuleNo: state.lostModuleNo,
          );
        },
      );
}

class _Result extends StatelessWidget {
  const _Result({
    required this.result,
    required this.lost,
    required this.lostModuleNo,
  });

  final MockResult result;
  final LateAnswers lost;
  final int lostModuleNo;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.appColors;
    final low = result.estLow;
    final high = result.estHigh;
    // The report cubit is read here, above the list, so the question cards
    // are direct children of the list and mount lazily.
    return ProtectedContent(
      watermark: true,
      child: BlocBuilder<MockReportCubit, MockReportState>(
        builder: (context, report) => MockPageColumn(
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                // Flush with the title below.
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size.square(AppSize.touchTarget),
                  alignment: AlignmentDirectional.centerStart,
                ),
                onPressed: () => context.go(AppRoutes.mockExams),
                child: const Text(MockCopy.backToHub),
              ),
            ),
            Text(
              MockCopy.reportTitle(
                report is MockReportLoaded ? report.report.mockNumber : null,
              ),
              style: text.headlineSmall,
            ),
            if (LearningCopy.lateAnswers(lost) case final line?)
              AppBanner(
                message: MockCopy.inModule(lostModuleNo, line),
                kind: AppBannerKind.warning,
              ),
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
                      value: domain.total == 0
                          ? 0
                          : domain.correct / domain.total,
                      valueLabel: '${domain.correct} / ${domain.total}',
                    ),
                ],
              ),
            Text(
              MockCopy.estimateNote,
              style: text.bodyMedium?.copyWith(color: colors.inkSecondary),
            ),
            ..._reportChildren(context, report),
          ],
        ),
      ),
    );
  }
}

/// The skills and question cards below the score, one list item each.
List<Widget> _reportChildren(BuildContext context, MockReportState state) {
  final text = Theme.of(context).textTheme;
  switch (state) {
    case MockReportLoading():
      return const [AppSkeleton(label: MockCopy.reportLoading)];
    case MockReportFailed(:final error):
      return [
        ErrorRetry(
          title: MockCopy.errorTitle(error.code),
          message: MockCopy.errorBody(error.code),
          onRetry: () => unawaited(context.read<MockReportCubit>().load()),
        ),
      ];
    case MockReportLoaded(:final report):
      Widget card(MockReportQuestion item) => ReviewQuestionCard(
        question: item.question,
        label: MockCopy.reportQuestion(item.moduleNo, item.number),
        keysVisible: report.keysVisible,
      );
      return [
        if (report.skills.isNotEmpty) SkillBreakdown(skills: report.skills),
        if (report.missed.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text(
              MockCopy.missedHeading(report.missed.length),
              style: text.titleLarge,
            ),
          ),
          ...report.missed.map(card),
        ],
        if (report.correct.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text(
              MockCopy.correctHeading(report.correct.length),
              style: text.titleLarge,
            ),
          ),
          ...report.correct.map(card),
        ],
      ];
  }
}
