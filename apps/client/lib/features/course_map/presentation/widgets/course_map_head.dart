import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_copy.dart';
import 'package:sat_east_client/shared/widgets/tint_grid_surface.dart';

/// Full-width page head on the tint grid: course title, the one-line method
/// and the course progress. From [AppSize.pageHeadSplit] wide, title and
/// progress sit side by side and the title grows.
class CourseMapHead extends StatelessWidget {
  const CourseMapHead({
    required this.title,
    required this.passed,
    required this.total,
    super.key,
    this.current,
  });

  final String title;
  final int passed;
  final int total;
  final MapTopic? current;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: TintGridSurface(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= AppSize.pageHeadSplit;
            final heading = _Heading(title: title, wide: wide);
            final progress = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.s2,
              children: [
                _Progress(passed: passed, total: total),
                if (current case final topic?)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () => context.go(
                        AppRoutes.topic(topic.id),
                        extra: topic.title,
                      ),
                      child: Text(
                        CourseMapCopy.continueTopic(
                          topic.sortLabel,
                          topic.title,
                        ),
                      ),
                    ),
                  ),
              ],
            );
            return Padding(
              padding: wide
                  ? const EdgeInsets.only(
                      top: AppSpace.s12,
                      bottom: AppSpace.s8,
                    )
                  : const EdgeInsets.only(
                      top: AppSpace.s6,
                      bottom: AppSpace.s5,
                    ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSize.readingColumn,
                  ),
                  // Same inset as the unit column below, so edges line up.
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.s4,
                    ),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(child: heading),
                              const SizedBox(width: AppSpace.s8),
                              SizedBox(
                                width: AppSize.pageHeadProgress,
                                child: progress,
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              heading,
                              const SizedBox(height: AppSpace.s4),
                              progress,
                            ],
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.wide});

  final String title;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: (wide ? AppType.pageTitleDesktop : AppType.pageTitle)
                .copyWith(color: colors.ink),
            textDirection: TextDirection.ltr,
          ),
        ),
        const SizedBox(height: AppSpace.s2),
        Text(
          CourseMapCopy.headSubtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.inkSecondary,
          ),
        ),
      ],
    );
  }
}

/// A 6px track filled to the passed share, then "X/Y".
class _Progress extends StatelessWidget {
  const _Progress({required this.passed, required this.total});

  final int passed;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final fraction = total == 0 ? 0.0 : passed / total;
    return Semantics(
      label: CourseMapCopy.progress(passed, total),
      excludeSemantics: true,
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: SizedBox(
                height: AppSize.progressThickness,
                child: ColoredBox(
                  color: colors.line,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: fraction),
                    duration: AppMotion.resolve(context, AppMotion.railFill),
                    curve: AppMotion.decelerate,
                    builder: (context, value, _) => Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FractionallySizedBox(
                        key: const ValueKey('course-progress-fill'),
                        widthFactor: value,
                        heightFactor: 1,
                        child: ColoredBox(color: colors.rail),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s3),
          Text(
            CourseMapCopy.headCount(passed, total),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
