import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Shown by both Turnstile views when the security check did not load.
class CaptchaLoadFailed extends StatelessWidget {
  const CaptchaLoadFailed({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpace.s2,
    children: [
      const Text("The security check didn't load."),
      LoadingButton(
        label: 'Try again',
        variant: AppButtonVariant.tertiary,
        onPressed: onRetry,
      ),
    ],
  );
}
