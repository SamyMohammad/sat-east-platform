import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// An error notice for use inside an `AppDialog`.
///
/// Like an error `AppBanner`, minus its `LayoutBuilder`: `AlertDialog`
/// measures its content's intrinsic size, which a `LayoutBuilder` cannot
/// answer. The optional action sits under the message.
class DialogErrorNotice extends StatelessWidget {
  const DialogErrorNotice({
    required this.message,
    super.key,
    this.actionLabel,
    this.onAction,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'Provide both actionLabel and onAction, or neither.',
       );

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = context.appColors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.s3),
      decoration: BoxDecoration(
        color: scheme.incorrectWash,
        border: Border.all(color: scheme.incorrectLine),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s3,
        children: [
          Icon(
            AppIcons.error,
            size: AppSize.iconSmall,
            color: scheme.incorrect,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.s2,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    textDirection: TextDirection.ltr,
                    style: Theme.of(
                      context,
                    ).textTheme.labelLarge?.copyWith(color: scheme.ink),
                  ),
                ),
                if (actionLabel != null)
                  TextButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
