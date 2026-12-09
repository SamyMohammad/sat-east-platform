import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';

/// One row of the order history. Tappable only when [onTap] is set.
class OrderTile extends StatelessWidget {
  const OrderTile({
    required this.order,
    required this.amount,
    super.key,
    this.onTap,
  });

  final Order order;
  final String amount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final loc = MaterialLocalizations.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: colors.inkSecondary,
    );
    final method = order.method;
    final created = order.createdAt;
    final decided = order.decidedAt;
    final reason = order.rejectReason;
    final details = [
      amount,
      if (method != null) PaymentsCopy.methodName(method),
    ].join(' · ');
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: colors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
                      order.courseTitle ?? '',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(details, style: theme.textTheme.bodyMedium),
                    Text(
                      PaymentsCopy.orderStatusLabel(order.status),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: order.status == OrderStatus.rejected
                            ? colors.incorrect
                            : null,
                      ),
                    ),
                    if (created != null)
                      Text(
                        PaymentsCopy.orderRequested(
                          loc.formatMediumDate(created),
                        ),
                        style: muted,
                      ),
                    if (decided != null)
                      Text(
                        PaymentsCopy.orderDecided(
                          loc.formatMediumDate(decided),
                        ),
                        style: muted,
                      ),
                    if (order.status == OrderStatus.rejected &&
                        reason != null &&
                        reason.isNotEmpty)
                      Text(PaymentsCopy.orderRejectReason(reason)),
                  ],
                ),
              ),
              if (onTap != null) const Icon(AppIcons.next),
            ],
          ),
        ),
      ),
    );
  }
}
