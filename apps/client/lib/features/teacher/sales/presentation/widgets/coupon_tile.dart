import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/coupons_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_page.dart';
import 'package:sat_east_client/shared/widgets/app_chip.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// One coupon: what it gives, who can use it, and its actions.
class CouponTile extends StatelessWidget {
  const CouponTile({
    required this.coupon,
    required this.busy,
    required this.enabled,
    required this.onEdit,
    required this.onToggle,
    super.key,
  });

  final Coupon coupon;

  /// This coupon's active flag is being saved.
  final bool busy;

  /// No other coupon is being saved.
  final bool enabled;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final details = [
      CouponsCopy.discount(coupon.discount),
      coupon.courseTitle ?? CouponsCopy.allCourses,
      CouponsCopy.usage(coupon.usedCount, coupon.maxUses),
      CouponsCopy.expiry(coupon.expiresAt),
    ];
    return SalesCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s3,
        children: [
          Wrap(
            spacing: AppSpace.s2,
            runSpacing: AppSpace.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(coupon.code, style: theme.textTheme.titleMedium),
              AppChip(label: CouponsCopy.status(coupon.status)),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s1,
            children: [
              for (final line in details)
                Text(
                  line,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
            ],
          ),
          Wrap(
            spacing: AppSpace.s2,
            runSpacing: AppSpace.s2,
            children: [
              LoadingButton(
                key: Key('coupon-edit-${coupon.id}'),
                label: CouponsCopy.edit,
                variant: AppButtonVariant.secondary,
                onPressed: enabled ? onEdit : null,
              ),
              LoadingButton(
                key: Key('coupon-toggle-${coupon.id}'),
                label: coupon.active
                    ? CouponsCopy.deactivate
                    : CouponsCopy.activate,
                variant: AppButtonVariant.tertiary,
                isLoading: busy,
                onPressed: enabled ? onToggle : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
