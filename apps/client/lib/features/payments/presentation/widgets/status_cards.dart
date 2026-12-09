import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/checkout_card.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

class UnderReviewCard extends StatelessWidget {
  const UnderReviewCard({
    required this.order,
    required this.onRefresh,
    super.key,
    this.errorText,
  });

  final Order order;
  final VoidCallback onRefresh;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final method = order.method;
    return CheckoutCard(
      title: PaymentsCopy.underReviewTitle,
      body: PaymentsCopy.underReviewBody,
      children: [
        if (order.courseTitle case final title?)
          Text(title, style: theme.textTheme.titleLarge),
        Text(
          [
            formatPrice(
              Price(currency: order.currency, amountMinor: order.amountMinor),
            ),
            if (method != null) PaymentsCopy.methodName(method),
          ].join(' - '),
          style: theme.textTheme.titleMedium?.copyWith(
            color: context.appColors.inkSecondary,
          ),
        ),
        LoadingButton(
          label: PaymentsCopy.refresh,
          variant: AppButtonVariant.secondary,
          expanded: true,
          onPressed: onRefresh,
          errorText: errorText,
        ),
      ],
    );
  }
}

/// The reject reason; the proof form follows it on the screen.
class RejectedCard extends StatelessWidget {
  const RejectedCard({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context) => CheckoutCard(
    title: PaymentsCopy.rejectedTitle,
    body: PaymentsCopy.rejectedBody,
    children: [
      if (order.rejectReason case final reason? when reason.trim().isNotEmpty)
        AppBanner(message: reason, kind: AppBannerKind.error),
    ],
  );
}

class EnrolledCard extends StatelessWidget {
  const EnrolledCard({required this.onOpenCourse, super.key});

  final VoidCallback onOpenCourse;

  @override
  Widget build(BuildContext context) => CheckoutCard(
    title: PaymentsCopy.enrolledTitle,
    body: PaymentsCopy.enrolledBody,
    children: [
      LoadingButton(
        label: PaymentsCopy.goToCourse,
        expanded: true,
        onPressed: onOpenCourse,
      ),
    ],
  );
}
