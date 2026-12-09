import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/checkout_card.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/copy_row.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Locked amount, receiver details, payment deadline and Cancel request.
/// [cancelError] is the error copy of a failed cancel, shown under the button.
class TransferCard extends StatelessWidget {
  const TransferCard({
    required this.order,
    required this.receiver,
    required this.isSubmitting,
    required this.onCancel,
    super.key,
    this.cancelError,
  });

  final Order order;
  final Receiver receiver;
  final bool isSubmitting;
  final VoidCallback onCancel;
  final String? cancelError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final method = order.method;
    final deadline = order.expiresAt;
    return CheckoutCard(
      title: PaymentsCopy.transferTitle,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s1,
          children: [
            Text(
              PaymentsCopy.amountLabel,
              style: theme.textTheme.labelLarge?.copyWith(
                color: context.appColors.inkSecondary,
              ),
            ),
            Text(
              formatPrice(
                Price(currency: order.currency, amountMinor: order.amountMinor),
              ),
              style: theme.textTheme.headlineMedium,
            ),
            if (method != null)
              Text(
                PaymentsCopy.methodName(method),
                style: theme.textTheme.bodyMedium,
              ),
          ],
        ),
        if (deadline != null) _Deadline(deadline),
        if (!receiver.isConfigured)
          const AppBanner(
            message: PaymentsCopy.notConfigured,
            kind: AppBannerKind.warning,
          )
        else
          ..._receiverRows(receiver),
        LoadingButton(
          label: PaymentsCopy.cancelRequest,
          variant: AppButtonVariant.secondary,
          expanded: true,
          onPressed: isSubmitting ? null : onCancel,
          errorText: cancelError,
        ),
      ],
    );
  }

  static List<Widget> _receiverRows(Receiver receiver) => switch (receiver) {
    InstapayReceiver(:final ipa, :final receiverName) => [
      CopyRow(label: PaymentsCopy.ipaLabel, value: ipa),
      CopyRow(label: PaymentsCopy.receiverLabel, value: receiverName),
    ],
    WalletReceiver(:final number, :final provider, :final receiverName) => [
      CopyRow(label: PaymentsCopy.walletLabel, value: number),
      if (provider.trim().isNotEmpty)
        CopyRow(
          label: PaymentsCopy.providerLabel,
          value: provider,
          copyable: false,
        ),
      CopyRow(label: PaymentsCopy.receiverLabel, value: receiverName),
    ],
  };
}

class _Deadline extends StatelessWidget {
  const _Deadline(this.expiresAt);

  final DateTime expiresAt;

  @override
  Widget build(BuildContext context) {
    final local = expiresAt.toLocal();
    final loc = MaterialLocalizations.of(context);
    final when =
        '${loc.formatMediumDate(local)}, '
        '${loc.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
    return Row(
      spacing: AppSpace.s2,
      children: [
        Icon(
          AppIcons.time,
          size: AppSize.iconSmall,
          color: context.appColors.warning,
        ),
        Expanded(
          child: Text(
            PaymentsCopy.payBy(when),
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
      ],
    );
  }
}
