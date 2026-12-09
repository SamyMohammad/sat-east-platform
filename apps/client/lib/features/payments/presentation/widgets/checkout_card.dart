import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// The bordered surface every checkout state is built from.
class CheckoutCard extends StatelessWidget {
  const CheckoutCard({
    required this.title,
    required this.children,
    super.key,
    this.body,
  });

  final String title;
  final String? body;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s5),
      decoration: BoxDecoration(
        color: context.appColors.surface,
        border: Border.all(color: context.appColors.line),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s4,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.headlineSmall),
          ),
          if (body case final text?)
            Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.appColors.inkSecondary,
              ),
            ),
          ...children,
        ],
      ),
    );
  }
}
