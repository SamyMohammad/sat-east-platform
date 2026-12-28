import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// The "Mark for review" toggle of the quiz, mock and homework headers.
class MarkForReviewButton extends StatelessWidget {
  const MarkForReviewButton({required this.marked, super.key, this.onMark});

  final bool marked;

  /// Null disables the toggle (e.g. time is up).
  final VoidCallback? onMark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    // Merged, or the toggle state sits on an extra button with no name.
    return MergeSemantics(
      child: Semantics(
        toggled: marked,
        button: true,
        child: OutlinedButton.icon(
          onPressed: onMark,
          icon: Icon(
            marked ? AppIcons.bookmarked : AppIcons.bookmark,
            size: AppSize.iconSmall,
          ),
          label: Text(
            marked ? 'Marked for review' : 'Mark for review',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: marked ? colors.ink : scheme.onSurface,
            backgroundColor: marked ? colors.brandWash : null,
            minimumSize: const Size(0, AppSize.examToggleHeight),
            tapTargetSize: MaterialTapTargetSize.padded,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s2,
              vertical: (AppSize.examToggleHeight - AppSize.iconSmall) / 2,
            ),
          ),
        ),
      ),
    );
  }
}
