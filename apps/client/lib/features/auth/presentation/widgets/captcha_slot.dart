import 'package:flutter/material.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';

/// The captcha challenge for a form, or nothing when captcha is off. The
/// loading label sits below the box: on Windows the native view paints over
/// anything inside it.
class CaptchaSlot extends StatelessWidget {
  const CaptchaSlot({
    required this.captcha,
    required this.controller,
    super.key,
  });

  final Captcha captcha;
  final CaptchaController controller;

  static const loading = 'Loading the security check…';

  @override
  Widget build(BuildContext context) => !captcha.enabled
      ? const SizedBox.shrink()
      : Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            captcha.buildView(controller),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) =>
                  controller.status == CaptchaStatus.loading
                  ? Text(loading, style: Theme.of(context).textTheme.bodySmall)
                  : const SizedBox.shrink(),
            ),
          ],
        );
}
