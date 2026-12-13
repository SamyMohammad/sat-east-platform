import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batch_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batch_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_dates.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_page.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// One batch of activation codes: its details, a way to copy the unused
/// codes, and who redeemed what (PAY-06).
class CodeBatchView extends StatelessWidget {
  const CodeBatchView({required this.batchId, super.key});

  final String batchId;

  @override
  Widget build(BuildContext context) => BlocProvider<CodeBatchCubit>(
    create: (_) {
      final cubit = getIt<CodeBatchCubit>();
      unawaited(cubit.load(batchId));
      return cubit;
    },
    child: SalesPage(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('batch-back'),
            onPressed: () => context.go(AppRoutes.teacherSalesCodes),
            icon: const Icon(AppIcons.back),
            label: const Text(CodesCopy.backToCodes),
          ),
        ),
        _Body(batchId: batchId),
      ],
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.batchId});

  final String batchId;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<CodeBatchCubit, CodeBatchState>(
        builder: (context, state) => switch (state.phase) {
          CodeBatchPhase.loading => const AppSkeleton(),
          CodeBatchPhase.error => ErrorRetry(
            title: CodesCopy.batchLoadErrorTitle,
            message: PaymentsCopy.errorBody(state.error?.code ?? ''),
            onRetry: () =>
                unawaited(context.read<CodeBatchCubit>().load(batchId)),
          ),
          CodeBatchPhase.notFound => EmptyState(
            title: CodesCopy.notFoundTitle,
            message: CodesCopy.notFoundBody,
            actionLabel: CodesCopy.backToCodes,
            onAction: () => context.go(AppRoutes.teacherSalesCodes),
          ),
          CodeBatchPhase.loaded => _Loaded(detail: state.data!),
        },
      );
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.detail});

  final CodeBatchDetail detail;

  Future<void> _copy(BuildContext context) async {
    final unused = detail.unusedCodes;
    final text = unused.map((code) => code.display).join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!context.mounted) return;
      showSalesMessage(context, CodesCopy.copied(unused.length));
    } on Object {
      // The clipboard can refuse (permissions, an insecure page): say so.
      if (!context.mounted) return;
      showSalesMessage(context, CodesCopy.copyFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final batch = detail.batch;
    final unused = detail.unusedCodes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s4,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s1,
          children: [
            Text(
              CodesCopy.batchLabel(batch),
              style: theme.textTheme.titleLarge,
            ),
            Text(
              [
                if (batch.courseTitle != null) batch.courseTitle!,
                formatSalesDay(batch.createdAt.toLocal()),
                CodesCopy.redeemedOf(batch.redeemedCount, batch.codeCount),
              ].join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.inkSecondary,
              ),
            ),
          ],
        ),
        Text(CodesCopy.shareWarning, style: theme.textTheme.bodyMedium),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: LoadingButton(
            key: const Key('batch-copy'),
            label: CodesCopy.copyUnused,
            icon: AppIcons.copy,
            onPressed: unused.isEmpty ? null : () => unawaited(_copy(context)),
          ),
        ),
        SalesCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s3,
            children: [for (final code in detail.codes) _CodeRow(code: code)],
          ),
        ),
      ],
    );
  }
}

class _CodeRow extends StatelessWidget {
  const _CodeRow({required this.code});

  final ActivationCode code;

  String get _status {
    final redeemedAt = code.redeemedAt;
    if (redeemedAt == null) return CodesCopy.notRedeemed;
    final who = [
      if (code.studentName != null && code.studentName!.trim().isNotEmpty)
        code.studentName!.trim(),
      if (code.studentEmail != null) code.studentEmail!,
    ];
    if (who.isEmpty) return CodesCopy.accountDeleted;
    return CodesCopy.redeemedBy(
      who.join(' · '),
      formatSalesDay(redeemedAt.toLocal()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s1,
      children: [
        SelectableText(
          code.display,
          style: theme.textTheme.titleMedium,
        ),
        Text(
          _status,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: context.appColors.inkSecondary,
          ),
        ),
      ],
    );
  }
}
