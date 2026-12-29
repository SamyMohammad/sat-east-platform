import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/route_refresh_listener.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_cubit.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_state.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_course_progress.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_expiry_banner.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_focus_row.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_greeting.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_hero.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_ledger.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_message_card.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_mock_banner.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) {
      final cubit = getIt<HomeCubit>();
      unawaited(cubit.load());
      return cubit;
    },
    child: const HomeView(),
  );
}

/// Container width from which the hero becomes two columns.
const double _wideBreakpoint = 900;

class HomeView extends StatelessWidget {
  const HomeView({super.key, this.accessApp});

  /// Access app: no activation or browse actions (null follows
  /// `Env.isAccessApp`).
  final bool? accessApp;

  void _onResume(BuildContext context) {
    final cubit = context.read<HomeCubit>();
    if (cubit.state case HomeLoaded(
      summary: HomeNotEnrolled() || HomeExpired(),
    )) {
      unawaited(cubit.refresh());
    }
  }

  @override
  Widget build(BuildContext context) => RouteRefreshListener(
    location: AppRoutes.home,
    refreshOnReselect: true,
    onRefresh: () => unawaited(context.read<HomeCubit>().retry()),
    onResume: accessApp ?? Env.isAccessApp ? () => _onResume(context) : null,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: SingleChildScrollView(
        primary: true,
        padding: pageGutters(context),
        child: BlocBuilder<HomeCubit, HomeState>(
          builder: (context, state) => switch (state) {
            HomeLoading() => const _Narrow(child: AppSkeleton()),
            HomeLoaded(summary: final HomeReady ready) => _ReadyBody(
              summary: ready,
              accessApp: accessApp,
            ),
            HomeLoaded(:final summary) => _Narrow(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.s6,
                children: [
                  HomeGreeting(firstName: summary.firstName),
                  if (summary case HomeFinished(
                    runningMockGroupId: final groupId?,
                  ))
                    HomeMockBanner(groupId: groupId),
                  HomeMessageCard(summary: summary, accessApp: accessApp),
                ],
              ),
            ),
            HomeFailed(:final error) => _Narrow(
              child: ErrorRetry(
                title: HomeCopy.errorTitle,
                message: HomeCopy.errorBody(error.code),
                onRetry: () => unawaited(context.read<HomeCubit>().retry()),
              ),
            ),
          },
        ),
      ),
    ),
  );
}

/// The reading-width column for the states without a hero.
class _Narrow extends StatelessWidget {
  const _Narrow({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSize.readingColumn),
      child: Padding(padding: const EdgeInsets.all(AppSpace.s4), child: child),
    ),
  );
}

class _ReadyBody extends StatelessWidget {
  const _ReadyBody({required this.summary, required this.accessApp});
  final HomeReady summary;
  final bool? accessApp;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= _wideBreakpoint;
      final line = BorderSide(
        color: context.appColors.line,
      );
      final recent = summary.recent;
      final focus = summary.focus;
      final ledger = recent == null
          ? null
          : HomeLedger(recent: recent, wide: wide);
      final focusRow = focus == null
          ? null
          : HomeFocusRow(focus: focus, wide: wide);
      Widget ruled(Widget child) => DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: line)),
        child: child,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary.runningMockGroupId case final groupId?)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: homeMaxWidth),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s4),
                  child: HomeMockBanner(groupId: groupId),
                ),
              ),
            ),
          HomeHero(summary: summary, wide: wide),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: homeMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (summary.expiry case final warning?)
                    Padding(
                      padding: const EdgeInsets.all(AppSpace.s4),
                      child: HomeExpiryBanner(
                        courseTitle: summary.courseTitle,
                        warning: warning,
                        accessApp: accessApp,
                      ),
                    ),
                  if (wide && (ledger != null || focusRow != null))
                    ruled(
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (ledger != null)
                              Expanded(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: focusRow == null
                                        ? null
                                        : Border(right: line),
                                  ),
                                  child: ledger,
                                ),
                              ),
                            if (focusRow != null) Expanded(child: focusRow),
                          ],
                        ),
                      ),
                    ),
                  if (!wide) ...[
                    ruled(HomeCourseStrip(summary: summary)),
                    if (ledger != null) ruled(ledger),
                    if (focusRow != null) ruled(focusRow),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}
