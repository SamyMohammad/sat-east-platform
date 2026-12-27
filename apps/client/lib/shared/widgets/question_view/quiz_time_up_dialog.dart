import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_overlays.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Blocking dialog shown when the quiz clock reaches zero. Closes any open
/// popover, sheet or dialog first so exactly one dialog is on screen, and
/// cannot be dismissed except through Continue. Call once per attempt: the
/// Cubit owns the once-only event.
Future<void> showQuizTimeUpDialog(
  BuildContext context, {
  required String title,
  required int answered,
  required VoidCallback onContinue,
  String? lateLine,
}) {
  // Sheets live on the nearest navigator; dialogs and popovers on the root.
  Navigator.of(context).popUntil((route) => route is! PopupRoute);
  Navigator.of(
    context,
    rootNavigator: true,
  ).popUntil((route) => route is! PopupRoute);
  final body = switch (answered) {
    _ when lateLine != null =>
      '$lateLine The quiz was submitted automatically. '
          'Unanswered questions count as incorrect.',
    0 =>
      "Time's up. You didn't answer any questions, "
          'so the quiz was submitted with no answers.',
    1 =>
      'Your 1 answer was saved and submitted automatically. '
          'Unanswered questions count as incorrect.',
    _ =>
      'Your $answered answers were saved and submitted automatically. '
          'Unanswered questions count as incorrect.',
  };
  return showAppDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => PopScope(
      canPop: false,
      child: AppDialog(
        title: "Time's up. $title submitted.",
        // AppDialog has no icon slot (title/content/actions only).
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s3,
          children: [
            Icon(
              AppIcons.time,
              size: AppSize.statusIcon,
              color: dialogContext.appColors.warning,
            ),
            Text(body),
          ],
        ),
        actions: [
          LoadingButton(
            label: 'Continue',
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onContinue();
            },
          ),
        ],
      ),
    ),
  );
}
