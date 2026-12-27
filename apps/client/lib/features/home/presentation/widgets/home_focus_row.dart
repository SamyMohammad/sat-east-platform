import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';
import 'package:sat_east_client/shared/widgets/focus_ring.dart';

/// The skill that costs the student most, linking to where to practise it.
class HomeFocusRow extends StatelessWidget {
  const HomeFocusRow({required this.focus, required this.wide, super.key});
  final HomeFocusSkill focus;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: FocusRingScope(
        child: InkWell(
          onTap: () => context.go(AppRoutes.topic(focus.topicId)),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: wide ? AppSpace.s8 + AppSpace.s2 : AppSpace.s4,
              vertical: wide ? AppSpace.s8 : AppSpace.s5,
            ),
            child: Row(
              spacing: AppSpace.s3 + AppSpace.s1 / 2,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.incorrectWash,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: SizedBox.square(
                    dimension: AppSize.iconTile,
                    child: Icon(
                      AppIcons.error,
                      size: AppSize.iconSmall,
                      color: colors.incorrect,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpace.s1,
                    children: [
                      Text(
                        HomeCopy.focusTitle(focus.name),
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        HomeCopy.focusBody(focus.missed, focus.attempts),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(AppIcons.next, color: colors.inkTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
