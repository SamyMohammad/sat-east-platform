import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/catalogue/presentation/widgets/catalogue_frame.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/choose_card.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/proof_form.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/status_cards.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/transfer_card.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({required this.slug, super.key, this.create});

  final String slug;

  /// Builds the cubit; defaults to the `get_it` factory. Tests inject one.
  final CheckoutCubit Function()? create;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey(slug),
    create: (_) {
      final cubit = create?.call() ?? getIt<CheckoutCubit>();
      unawaited(cubit.load(slug));
      return cubit;
    },
    child: CheckoutView(
      slug: slug,
      onOpenCourse: () => context.go(AppRoutes.courses),
    ),
  );
}

class CheckoutView extends StatelessWidget {
  const CheckoutView({
    required this.slug,
    required this.onOpenCourse,
    super.key,
    this.now = DateTime.now,
  });

  final String slug;
  final VoidCallback onOpenCourse;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => CatalogueFrame(
    fallbackLocation: AppRoutes.coursePage(slug),
    showTitle: false,
    child: BlocBuilder<CheckoutCubit, CheckoutState>(
      builder: (context, state) => switch (state) {
        CheckoutLoading() => const Padding(
          padding: EdgeInsets.all(AppSpace.s6),
          child: AppSkeleton(),
        ),
        CheckoutFailed(:final error) => ErrorRetry(
          title: PaymentsCopy.loadErrorTitle,
          message: PaymentsCopy.errorBody(error.code),
          onRetry: () => unawaited(context.read<CheckoutCubit>().load(slug)),
        ),
        _ => SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.s6),
          child: _Content(state: state, now: now, onOpenCourse: onOpenCourse),
        ),
      },
    ),
  );
}

class _Content extends StatelessWidget {
  const _Content({
    required this.state,
    required this.now,
    required this.onOpenCourse,
  });

  final CheckoutState state;
  final DateTime Function() now;
  final VoidCallback onOpenCourse;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CheckoutCubit>();
    return switch (state) {
      final CheckoutChoose choose => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s3,
        children: [
          ChooseCard(
            state: choose,
            now: now,
            onBuy: (method, date, coupon) =>
                unawaited(cubit.createOrder(method, date, coupon: coupon)),
          ),
          Text(
            PaymentsCopy.refundNote(choose.refundWindowHours),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.appColors.inkSecondary,
            ),
          ),
        ],
      ),
      CheckoutAwaitingPayment(
        :final order,
        :final receiver,
        :final proofDraft,
        :final isSubmitting,
        :final actionError,
      ) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s4,
          children: [
            TransferCard(
              order: order,
              receiver: receiver,
              isSubmitting: isSubmitting,
              onCancel: () => unawaited(_confirmCancel(context, cubit)),
              // With no proof form, a failed cancel is the only error source.
              cancelError: receiver.isConfigured || actionError == null
                  ? null
                  : PaymentsCopy.errorBody(actionError.code),
            ),
            if (receiver.isConfigured)
              ProofForm(
                image: proofDraft.image,
                isSubmitting: isSubmitting,
                errorText: actionError == null
                    ? null
                    : PaymentsCopy.errorBody(actionError.code),
                onPick: () => unawaited(cubit.pickProof()),
                onSubmit: (reference, sender) =>
                    unawaited(cubit.submitProof(reference, sender)),
              ),
          ],
        ),
      CheckoutRejected(
        :final order,
        :final proofDraft,
        :final isSubmitting,
        :final actionError,
      ) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s4,
          children: [
            RejectedCard(order: order),
            ProofForm(
              image: proofDraft.image,
              isSubmitting: isSubmitting,
              errorText: actionError == null
                  ? null
                  : PaymentsCopy.errorBody(actionError.code),
              onPick: () => unawaited(cubit.pickProof()),
              onSubmit: (reference, sender) =>
                  unawaited(cubit.submitProof(reference, sender)),
            ),
          ],
        ),
      CheckoutUnderReview(:final order, :final actionError) => UnderReviewCard(
        order: order,
        onRefresh: () => unawaited(cubit.refresh()),
        errorText: actionError == null
            ? null
            : PaymentsCopy.errorBody(actionError.code),
      ),
      CheckoutEnrolled() => EnrolledCard(onOpenCourse: onOpenCourse),
      CheckoutLoading() || CheckoutFailed() => const SizedBox.shrink(),
    };
  }

  Future<void> _confirmCancel(BuildContext context, CheckoutCubit cubit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        title: PaymentsCopy.cancelTitle,
        content: const Text(PaymentsCopy.cancelBody),
        actions: [
          LoadingButton(
            label: PaymentsCopy.keepRequest,
            variant: AppButtonVariant.tertiary,
            onPressed: () => Navigator.of(dialog).pop(false),
          ),
          LoadingButton(
            label: PaymentsCopy.cancelRequest,
            variant: AppButtonVariant.destructive,
            onPressed: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    );
    if (confirmed ?? false) unawaited(cubit.cancelOrder());
  }
}
