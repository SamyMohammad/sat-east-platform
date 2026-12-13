import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/coupons_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupons_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupons_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/coupon_form_dialog.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/coupon_tile.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_page.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The Coupons tab (PAY-05): create, edit, activate and deactivate coupons.
class CouponsTab extends StatelessWidget {
  /// [now] is injectable so the date picker is deterministic in tests.
  const CouponsTab({this.now = DateTime.now, super.key});

  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => BlocProvider<CouponsCubit>(
    create: (_) {
      final cubit = getIt<CouponsCubit>();
      unawaited(cubit.load());
      return cubit;
    },
    child: BlocListener<CouponsCubit, CouponsState>(
      listenWhen: (a, b) => a.busyId != null && b.busyId == null,
      listener: (context, state) {
        final error = state.actionError;
        if (error != null) {
          showSalesMessage(context, CouponsCopy.saveError(error.code));
        }
      },
      child: _CouponsView(now: now),
    ),
  );
}

class _CouponsView extends StatelessWidget {
  const _CouponsView({required this.now});

  final DateTime Function() now;

  Future<void> _openForm(BuildContext context, {Coupon? coupon}) async {
    final cubit = context.read<CouponsCubit>();
    final saved = await showCouponFormDialog(context, coupon: coupon, now: now);
    if (!saved || !context.mounted) return;
    showSalesMessage(context, CouponsCopy.saved);
    unawaited(cubit.refresh());
  }

  Future<void> _toggle(BuildContext context, Coupon coupon) async {
    final cubit = context.read<CouponsCubit>();
    if (!coupon.active) {
      unawaited(cubit.setActive(coupon, active: true));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        title: CouponsCopy.deactivateTitle,
        content: const Text(CouponsCopy.deactivateBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text(CouponsCopy.cancel),
          ),
          LoadingButton(
            key: const Key('coupon-deactivate-confirm'),
            label: CouponsCopy.deactivate,
            variant: AppButtonVariant.destructive,
            onPressed: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    );
    if (confirmed ?? false) unawaited(cubit.setActive(coupon, active: false));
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
            Text(CouponsCopy.title, style: theme.textTheme.titleLarge),
            LoadingButton(
              key: const Key('coupon-new'),
              label: CouponsCopy.newCoupon,
              icon: AppIcons.add,
              onPressed: () => unawaited(_openForm(context)),
            ),
          ],
        ),
        Text(CouponsCopy.note, style: theme.textTheme.bodyMedium),
        BlocBuilder<CouponsCubit, CouponsState>(
          builder: (context, state) => switch (state.phase) {
            CouponsPhase.loading => const AppSkeleton(),
            CouponsPhase.error => ErrorRetry(
              title: CouponsCopy.loadErrorTitle,
              message: PaymentsCopy.errorBody(state.error?.code ?? ''),
              onRetry: () => unawaited(context.read<CouponsCubit>().load()),
            ),
            CouponsPhase.loaded when state.coupons.isEmpty => const EmptyState(
              title: CouponsCopy.emptyTitle,
              message: CouponsCopy.emptyBody,
            ),
            CouponsPhase.loaded => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.s3,
              children: [
                for (final coupon in state.coupons)
                  CouponTile(
                    key: ValueKey(coupon.id),
                    coupon: coupon,
                    busy: state.busyId == coupon.id,
                    enabled: state.busyId == null,
                    onEdit: () => unawaited(_openForm(context, coupon: coupon)),
                    onToggle: () => unawaited(_toggle(context, coupon)),
                  ),
              ],
            ),
          },
        ),
      ],
    );
  }
}
