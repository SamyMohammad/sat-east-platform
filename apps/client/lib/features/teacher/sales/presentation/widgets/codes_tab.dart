import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/codes_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batches_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batches_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_dates.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/generate_codes_dialog.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_page.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_pager.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The Codes tab (PAY-06): generate a batch of activation codes and open a
/// batch to see its codes.
class CodesTab extends StatelessWidget {
  const CodesTab({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider<CodeBatchesCubit>(
    create: (_) {
      final cubit = getIt<CodeBatchesCubit>();
      unawaited(cubit.load());
      return cubit;
    },
    child: const _CodesView(),
  );
}

class _CodesView extends StatelessWidget {
  const _CodesView();

  Future<void> _generate(BuildContext context) async {
    final cubit = context.read<CodeBatchesCubit>();
    final router = GoRouter.of(context);
    final maxCount = cubit.state.data?.maxCount ?? defaultMaxCodes;
    final batchId = await showGenerateCodesDialog(
      context,
      maxCount: maxCount,
      // The batch may have been saved even though the answer was lost.
      onUnconfirmed: () => unawaited(cubit.refresh()),
    );
    if (batchId != null) router.go(AppRoutes.teacherSalesCodeBatch(batchId));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SalesPage(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.s3,
          runSpacing: AppSpace.s2,
          children: [
            Text(CodesCopy.title, style: theme.textTheme.titleLarge),
            LoadingButton(
              key: const Key('codes-generate'),
              label: CodesCopy.generate,
              icon: AppIcons.add,
              onPressed: () => unawaited(_generate(context)),
            ),
          ],
        ),
        Text(CodesCopy.note, style: theme.textTheme.bodyMedium),
        BlocBuilder<CodeBatchesCubit, CodeBatchesState>(
          builder: (context, state) => switch (state.phase) {
            CodeBatchesPhase.loading => const AppSkeleton(),
            CodeBatchesPhase.error => ErrorRetry(
              title: CodesCopy.loadErrorTitle,
              message: PaymentsCopy.errorBody(state.error?.code ?? ''),
              onRetry: () =>
                  unawaited(context.read<CodeBatchesCubit>().retry()),
            ),
            CodeBatchesPhase.loaded when state.data!.rows.isEmpty =>
              const EmptyState(
                title: CodesCopy.emptyTitle,
                message: CodesCopy.emptyBody,
              ),
            CodeBatchesPhase.loaded => _Loaded(page: state.data!),
          },
        ),
      ],
    );
  }
}

/// Used for the dialog's limit until the first page says what the server's
/// `code_batch_max` is.
const defaultMaxCodes = 100;

class _Loaded extends StatelessWidget {
  const _Loaded({required this.page});

  final CodeBatchesPage page;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CodeBatchesCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s3,
      children: [
        for (final batch in page.rows)
          _BatchCard(key: ValueKey(batch.batchId), batch: batch),
        SalesPager(
          start: page.start,
          end: page.end,
          total: page.total,
          onPrevious: page.hasPrevious
              ? () => unawaited(cubit.previousPage())
              : null,
          onNext: page.hasNext ? () => unawaited(cubit.nextPage()) : null,
        ),
      ],
    );
  }
}

class _BatchCard extends StatelessWidget {
  const _BatchCard({required this.batch, super.key});

  final CodeBatch batch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final details = [
      batch.courseTitle ?? '',
      formatSalesDay(batch.createdAt.toLocal()),
      CodesCopy.redeemedOf(batch.redeemedCount, batch.codeCount),
    ].where((line) => line.isNotEmpty);
    return Material(
      color: colors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: colors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('code-batch-${batch.batchId}'),
        onTap: () => context.go(AppRoutes.teacherSalesCodeBatch(batch.batchId)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpace.s1,
                  children: [
                    Text(
                      CodesCopy.batchLabel(batch),
                      style: theme.textTheme.titleMedium,
                    ),
                    for (final line in details)
                      Text(
                        line,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.inkSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(AppIcons.next),
            ],
          ),
        ),
      ),
    );
  }
}
