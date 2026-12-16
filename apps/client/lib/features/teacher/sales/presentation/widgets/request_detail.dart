import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_request.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/refund_window_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/refund_window_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/proof_screenshot.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/reject_request_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_chip.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Everything a reviewer needs to decide one request. Needs a
/// [RequestDecisionCubit] above it, and a [RefundWindowCubit] when
/// [canRefund] is true.
class RequestDetail extends StatelessWidget {
  const RequestDetail({
    required this.request,
    this.canRefund = false,
    super.key,
  });

  final PaymentRequest request;

  /// The teacher (not the assistant) may refund an approved order.
  final bool canRefund;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final method = request.method;
    final testDate = request.targetTestDate;
    final decided = request.decidedAt;
    final reason = request.rejectReason;
    final underReview = request.status == OrderStatus.underReview;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s4,
        children: [
          Text(request.courseTitle, style: theme.textTheme.titleLarge),
          AppChip(label: PaymentsCopy.orderStatusLabel(request.status)),
          _Field(
            label: SalesCopy.fieldStudent,
            value: [
              request.studentLabel,
              if (request.studentEmail case final email?
                  when email != request.studentLabel)
                email,
            ].join('\n'),
          ),
          _Field(label: SalesCopy.fieldCourse, value: request.courseTitle),
          _Field(
            label: SalesCopy.fieldAmount,
            value: formatPrice(
              Price(
                currency: request.currency,
                amountMinor: request.amountMinor,
              ),
            ),
          ),
          if (method != null)
            _Field(
              label: SalesCopy.fieldMethod,
              value: PaymentsCopy.methodName(method),
            ),
          if (testDate != null)
            _Field(
              label: SalesCopy.fieldTestDate,
              value: MaterialLocalizations.of(
                context,
              ).formatMediumDate(testDate),
            ),
          _Field(
            label: SalesCopy.fieldRequested,
            value: _dateTime(context, request.createdAt),
          ),
          if (decided != null)
            _Field(
              label: SalesCopy.fieldDecided,
              value: _dateTime(context, decided),
            ),
          if (request.status == OrderStatus.rejected &&
              reason != null &&
              reason.isNotEmpty)
            _Field(label: SalesCopy.fieldRejectReason, value: reason),
          _ProofSection(proof: request.proof),
          if (underReview) ...[
            const AppBanner(
              message: SalesCopy.fraudWarning,
              kind: AppBannerKind.warning,
            ),
            _DecisionButtons(request: request),
          ],
          if (canRefund &&
              request.status == OrderStatus.approved &&
              decided != null)
            _RefundButton(request: request, decidedAt: decided),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s1,
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: context.appColors.inkSecondary,
          ),
        ),
        SelectableText(value, style: theme.textTheme.bodyLarge),
      ],
    );
  }
}

class _ProofSection extends StatelessWidget {
  const _ProofSection({required this.proof});

  final PaymentProof? proof;

  @override
  Widget build(BuildContext context) {
    final proof = this.proof;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s3,
      children: [
        Text(
          SalesCopy.proofTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (proof == null)
          const Text(SalesCopy.noProof)
        else ...[
          _Field(label: SalesCopy.fieldReference, value: proof.reference),
          _Field(label: SalesCopy.fieldSender, value: proof.sender),
          _Field(
            label: SalesCopy.fieldSubmitted,
            value: _dateTime(context, proof.submittedAt),
          ),
          BlocProvider<ProofImageCubit>(
            key: ValueKey(proof.screenshotPath),
            create: (_) {
              final cubit = getIt<ProofImageCubit>();
              unawaited(cubit.load(proof.screenshotPath));
              return cubit;
            },
            child: const ProofScreenshot(),
          ),
        ],
      ],
    );
  }
}

class _DecisionButtons extends StatelessWidget {
  const _DecisionButtons({required this.request});

  final PaymentRequest request;

  Future<void> _approve(BuildContext context) async {
    final cubit = context.read<RequestDecisionCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: SalesCopy.approveTitle,
        content: Text(
          SalesCopy.approveBody(request.studentLabel, request.courseTitle),
          textDirection: TextDirection.ltr,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(SalesCopy.cancel),
          ),
          LoadingButton(
            label: SalesCopy.approve,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed ?? false) unawaited(cubit.approve(request.orderId));
  }

  Future<void> _reject(BuildContext context) async {
    final cubit = context.read<RequestDecisionCubit>();
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const RejectRequestDialog(),
    );
    if (reason != null) unawaited(cubit.reject(request.orderId, reason));
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<RequestDecisionCubit, RequestDecisionState>(
    builder: (context, state) {
      final submitting = state is RequestDecisionSubmitting;
      final approving = submitting && state.decision == RequestDecision.approve;
      final rejecting = submitting && state.decision == RequestDecision.reject;
      return Wrap(
        spacing: AppSpace.s3,
        runSpacing: AppSpace.s3,
        children: [
          LoadingButton(
            label: SalesCopy.approve,
            isLoading: approving,
            onPressed: submitting ? null : () => unawaited(_approve(context)),
          ),
          LoadingButton(
            label: SalesCopy.reject,
            variant: AppButtonVariant.destructive,
            isLoading: rejecting,
            onPressed: submitting ? null : () => unawaited(_reject(context)),
          ),
        ],
      );
    },
  );
}

/// The Refund button, only while the refund window is open. The server
/// re-checks the window, so a stale button just shows the closed-window copy.
class _RefundButton extends StatelessWidget {
  const _RefundButton({required this.request, required this.decidedAt});

  final PaymentRequest request;
  final DateTime decidedAt;

  Future<void> _refund(BuildContext context) async {
    final cubit = context.read<RequestDecisionCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: SalesCopy.refundTitle,
        content: Text(
          SalesCopy.refundBody(request.studentLabel, request.courseTitle),
          textDirection: TextDirection.ltr,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(SalesCopy.cancel),
          ),
          LoadingButton(
            label: SalesCopy.refund,
            variant: AppButtonVariant.destructive,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed ?? false) unawaited(cubit.refund(request.orderId));
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<RefundWindowCubit, RefundWindowState>(
        builder: (context, window) {
          if (!context.read<RefundWindowCubit>().isOpen(decidedAt)) {
            return const SizedBox.shrink();
          }
          return BlocBuilder<RequestDecisionCubit, RequestDecisionState>(
            builder: (context, state) {
              final submitting = state is RequestDecisionSubmitting;
              final refunding =
                  submitting && state.decision == RequestDecision.refund;
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: LoadingButton(
                  label: SalesCopy.refund,
                  variant: AppButtonVariant.destructive,
                  isLoading: refunding,
                  onPressed: submitting
                      ? null
                      : () => unawaited(_refund(context)),
                ),
              );
            },
          );
        },
      );
}

String _dateTime(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final loc = MaterialLocalizations.of(context);
  return '${loc.formatMediumDate(local)} '
      '${loc.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}
