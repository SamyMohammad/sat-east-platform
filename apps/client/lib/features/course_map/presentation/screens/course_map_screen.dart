import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/route_refresh_listener.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/access_notice.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_copy.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_marks.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_cubit.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_state.dart';
import 'package:sat_east_client/features/course_map/presentation/widgets/course_map_head.dart';
import 'package:sat_east_client/features/course_map/presentation/widgets/unit_section.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/initial_scroll_reveal.dart';

class CourseMapScreen extends StatelessWidget {
  const CourseMapScreen({super.key, this.slug});

  final String? slug;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey(slug),
    create: (_) {
      final cubit = getIt<CourseMapCubit>();
      unawaited(cubit.load(slug: slug));
      return cubit;
    },
    child: const CourseMapView(),
  );
}

/// Reads [CourseMapCubit] from context (testable with a mock cubit).
class CourseMapView extends StatelessWidget {
  const CourseMapView({super.key, this.accessApp});

  /// Access app: no activation or purchase UI (null follows
  /// [Env.isAccessApp]).
  final bool? accessApp;

  void _onResume(BuildContext context) {
    final cubit = context.read<CourseMapCubit>();
    if (cubit.state case CourseMapFailed(
      error: AppError(
        code: ErrorCodes.notEnrolled || ErrorCodes.accessExpired,
      ),
    )) {
      unawaited(cubit.refresh());
    }
  }

  @override
  Widget build(BuildContext context) => RouteRefreshListener(
    location: AppRoutes.courses,
    refreshOnReselect: true,
    onRefresh: () => unawaited(context.read<CourseMapCubit>().retry()),
    onResume: accessApp ?? Env.isAccessApp ? () => _onResume(context) : null,
    child: BlocBuilder<CourseMapCubit, CourseMapState>(
      builder: (context, state) {
        final isAccessApp = accessApp ?? Env.isAccessApp;
        return InitialScrollReveal(
          ready: state is CourseMapLoaded,
          alignment: 1 / 3,
          alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
          builder: (targetKey) => switch (state) {
            CourseMapLoading() => const _Padded(child: AppSkeleton()),
            CourseMapLoaded(:final map, :final justUnlocked, :final step) =>
              _Loaded(
                map: map,
                justUnlocked: justUnlocked,
                step: step,
                accessApp: isAccessApp,
                targetKey: targetKey,
              ),
            CourseMapFailed(:final error) => _Padded(
              child: _Failed(error: error, accessApp: isAccessApp),
            ),
          },
        );
      },
    ),
  );
}

class _Padded extends StatelessWidget {
  const _Padded({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: true,
    padding: pageGutters(context),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.readingColumn),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s4),
          child: child,
        ),
      ),
    ),
  );
}

class _Loaded extends StatelessWidget {
  const _Loaded({
    required this.map,
    required this.justUnlocked,
    required this.step,
    required this.accessApp,
    required this.targetKey,
  });

  final bool accessApp;
  final GlobalKey targetKey;
  final CourseMap map;
  final Set<String> justUnlocked;
  final CurrentStep? step;

  @override
  Widget build(BuildContext context) {
    if (map.units.isEmpty) {
      return const _Padded(
        child: EmptyState(
          illustration: AppIllustrationName.emptyCourses,
          title: CourseMapCopy.emptyTitle,
          message: CourseMapCopy.emptyBody,
        ),
      );
    }
    void onUnlockComplete() {
      final cubit = context.read<CourseMapCubit>();
      final current = cubit.state;
      if (current is CourseMapLoaded &&
          identical(current.justUnlocked, justUnlocked)) {
        cubit.acknowledgeUnlock();
      }
    }

    final current = map.units
        .expand((unit) => unit.topics)
        .where(
          (topic) => topicMarkOf(topic, map.continueTopic) == TopicMark.current,
        )
        .firstOrNull;

    return SingleChildScrollView(
      key: PageStorageKey(map.courseId),
      primary: true,
      padding:
          pageGutters(context) + const EdgeInsets.only(bottom: AppSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CourseMapHead(
            title: map.title,
            passed: map.passedCount,
            total: map.topicCount,
            current: current,
          ),
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.readingColumn,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!accessApp && map.access == CourseAccess.preview) ...[
                      const SizedBox(height: AppSpace.s4),
                      AppBanner(
                        message: CourseMapCopy.previewBanner,
                        actionLabel: CourseMapCopy.enterActivationCode,
                        onAction: () => context.go(AppRoutes.activate),
                      ),
                    ],
                    if (map.access == CourseAccess.staff) ...[
                      const SizedBox(height: AppSpace.s4),
                      AppBanner(
                        message: CourseMapCopy.staffBanner,
                        actionLabel: CourseMapCopy.backToTeacher,
                        onAction: () => context.go(AppRoutes.teacher),
                      ),
                    ],
                    for (final unit in map.units)
                      AppMotion.reveal(
                        context,
                        UnitSection(
                          unit: unit,
                          continueTopic: map.continueTopic,
                          currentCardKey: targetKey,
                          step: step,
                          justUnlocked: justUnlocked,
                          onUnlockComplete: onUnlockComplete,
                          accessApp: accessApp,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.error, required this.accessApp});

  final AppError error;
  final bool accessApp;

  @override
  Widget build(BuildContext context) => switch (error.code) {
    ErrorCodes.notEnrolled ||
    ErrorCodes.accessExpired when accessApp => AccessNotice(
      expired: error.code == ErrorCodes.accessExpired,
      onCheckAgain: () => unawaited(context.read<CourseMapCubit>().retry()),
    ),
    ErrorCodes.notEnrolled => EmptyState(
      title: CourseMapCopy.notEnrolledTitle,
      message: CourseMapCopy.notEnrolledBody,
      actionLabel: CourseMapCopy.enterActivationCode,
      onAction: () => context.go(AppRoutes.activate),
      secondaryActionLabel: CourseMapCopy.browseCourses,
      onSecondaryAction: () => context.go(AppRoutes.catalogue),
    ),
    ErrorCodes.accessExpired => EmptyState(
      title: CourseMapCopy.expiredTitle,
      message: CourseMapCopy.expiredBuyBody,
      actionLabel: CourseMapCopy.browseCourses,
      onAction: () => context.go(AppRoutes.catalogue),
      secondaryActionLabel: CourseMapCopy.enterActivationCode,
      onSecondaryAction: () => context.go(AppRoutes.activate),
    ),
    final code => ErrorRetry(
      title: CourseMapCopy.errorTitle,
      message: CourseMapCopy.errorBody(code),
      onRetry: () => context.read<CourseMapCubit>().retry(),
    ),
  };
}
