import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_hues.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_steps.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/shared/widgets/icon_tile.dart';

/// One step on the topic's path: the step's icon tile with a status badge,
/// its title and status word, then [children]. A rail joins the tile to the
/// next step's tile unless [last]. The current step sits on a soft wash.
class TopicStepTile extends StatelessWidget {
  const TopicStepTile({
    required this.icon,
    required this.hue,
    required this.title,
    required this.state,
    required this.children,
    super.key,
    this.last = false,
  });

  final IconData icon;
  final SubjectHue hue;
  final String title;
  final TopicStepState state;
  final List<Widget> children;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final current = state == TopicStepState.current;
    final locked = state == TopicStepState.locked;
    final status = switch (state) {
      TopicStepState.done => TopicCopy.stepDone,
      TopicStepState.current => TopicCopy.stepCurrent,
      TopicStepState.locked => TopicCopy.stepLocked,
      TopicStepState.open => null,
    };
    final statusColor = switch (state) {
      TopicStepState.done => colors.correct,
      TopicStepState.current => colors.brand,
      TopicStepState.open || TopicStepState.locked => colors.inkTertiary,
    };
    const railStart = AppSpace.s3 + (AppSize.iconTile - AppSize.railWidth) / 2;
    return Stack(
      children: [
        if (!last)
          PositionedDirectional(
            start: railStart,
            top: AppSpace.s3 + AppSize.iconTile + AppSpace.s1,
            bottom: 0,
            child: ExcludeSemantics(
              child: SizedBox(
                width: AppSize.railWidth,
                child: ColoredBox(
                  color: state == TopicStepState.done
                      ? colors.correctLine
                      : colors.line,
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.only(bottom: last ? 0 : AppSpace.s2),
          // A Material, not a DecoratedBox, so list rows keep their ink.
          child: Material(
            color: current ? colors.brandWash : Colors.transparent,
            shape: RoundedRectangleBorder(
              side: current
                  ? BorderSide(color: colors.brandLine)
                  : BorderSide.none,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.s3,
                children: [
                  _StatusTile(icon: icon, hue: hue, state: state),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpace.s2,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AppSize.iconTile,
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runAlignment: WrapAlignment.center,
                            spacing: AppSpace.s2,
                            children: [
                              Text(
                                title,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: locked
                                      ? colors.inkSecondary
                                      : colors.ink,
                                ),
                              ),
                              if (status != null)
                                Text(
                                  status,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: statusColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        ...children,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The step's hued icon tile with a corner badge: a check when done, a lock
/// when locked. The status word beside it carries the meaning.
class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.icon,
    required this.hue,
    required this.state,
  });

  final IconData icon;
  final SubjectHue hue;
  final TopicStepState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final badge = switch (state) {
      TopicStepState.done => (
        AppIcons.stepDone,
        colors.correct,
        colors.onBrand,
      ),
      TopicStepState.locked => (
        AppIcons.locked,
        colors.lineStrong,
        colors.surface,
      ),
      TopicStepState.current || TopicStepState.open => null,
    };
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: AppSize.iconTile,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            IconTile(icon, hue: hue),
            if (badge case (final glyph, final fill, final ink))
              PositionedDirectional(
                end: -AppSpace.s1,
                bottom: -AppSpace.s1,
                child: Container(
                  width: AppSize.stepBadge,
                  height: AppSize.stepBadge,
                  decoration: BoxDecoration(
                    color: fill,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.surface,
                      width: AppStroke.strong,
                    ),
                  ),
                  child: Icon(glyph, size: AppSize.stepBadgeIcon, color: ink),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
