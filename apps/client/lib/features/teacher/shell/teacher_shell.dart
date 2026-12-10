import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/route_refresh_listener.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_counts_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/features/teacher/shell/teacher_bottom_navigation.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_header.dart';

class TeacherShell extends StatefulWidget {
  const TeacherShell({
    super.key,
    this.child,
    this.purchaseEnabled = Env.enablePurchase,
    this.assistant = false,
  });

  final Widget? child;

  /// Shows the Sales entry and its pending badge (S3-7).
  final bool purchaseEnabled;

  /// An assistant sees Sales only: no question review, no bottom navigation
  /// and no [ReviewCountsCubit], whose RPCs are teacher-only (S3-2).
  final bool assistant;

  @override
  State<TeacherShell> createState() => _TeacherShellState();
}

class _TeacherShellState extends State<TeacherShell> {
  ReviewCountsCubit? _counts;
  SalesCountCubit? _sales;

  @override
  void initState() {
    super.initState();
    if (!widget.assistant) {
      _counts = getIt<ReviewCountsCubit>();
      unawaited(_counts!.refresh());
    }
    if (widget.purchaseEnabled || widget.assistant) {
      _sales = getIt<SalesCountCubit>();
      unawaited(_sales!.load());
    }
  }

  @override
  void dispose() {
    if (_counts case final counts?) unawaited(counts.close());
    if (_sales case final sales?) unawaited(sales.close());
    super.dispose();
  }

  void _refresh() {
    if (_counts case final counts?) unawaited(counts.refresh());
    if (_sales case final sales?) unawaited(sales.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final body = _shell(context);
    return MultiBlocProvider(
      providers: [
        if (_counts case final counts?)
          BlocProvider<ReviewCountsCubit>.value(value: counts),
        // Provided above the body so a Sales tab can refresh the badge
        // after a decision (S3-4).
        if (_sales case final sales?)
          BlocProvider<SalesCountCubit>.value(value: sales),
      ],
      child: GoRouter.maybeOf(context) == null
          ? body
          : RouteRefreshListener(
              location: GoRouterState.of(context).uri.path,
              refreshOnReselect: true,
              onRefresh: _refresh,
              child: body,
            ),
    );
  }

  Widget _shell(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final expanded =
          AppLayout.forWidth(constraints.maxWidth) == AppLayout.expanded;
      return Scaffold(
        bottomNavigationBar: expanded || widget.assistant
            ? null
            : TeacherBottomNavigation(
                path: GoRouter.maybeOf(context) == null
                    ? ''
                    : GoRouterState.of(context).uri.path,
                reviewBadge: const _ReviewBadge(),
                onSelected: (path) => context.go(path),
              ),
        appBar: expanded
            ? null
            : AppBar(
                title: Text(
                  widget.assistant ? SalesCopy.assistantArea : 'Teacher area',
                ),
              ),
        drawer: expanded
            ? null
            : Drawer(
                child: SafeArea(
                  child: _TeacherNavigation(
                    showSales: widget.purchaseEnabled || widget.assistant,
                    assistant: widget.assistant,
                  ),
                ),
              ),
        body: SafeArea(
          child: Row(
            children: [
              if (expanded) ...[
                SizedBox(
                  width: AppSize.shellSidebar,
                  child: _TeacherNavigation(
                    showSales: widget.purchaseEnabled || widget.assistant,
                    assistant: widget.assistant,
                  ),
                ),
                const VerticalDivider(width: AppStroke.thin),
              ],
              Expanded(child: widget.child ?? const _BuilderPlaceholder()),
            ],
          ),
        ),
      );
    },
  );
}

class _TeacherNavigation extends StatelessWidget {
  const _TeacherNavigation({required this.showSales, required this.assistant});

  final bool showSales;
  final bool assistant;

  void _go(BuildContext context, String path) {
    Scaffold.maybeOf(context)?.closeDrawer();
    context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settingsSelected =
        GoRouter.maybeOf(context) != null &&
        GoRouterState.of(context).uri.path == '/teacher/settings';
    final reviewSelected =
        GoRouter.maybeOf(context) != null &&
        GoRouterState.of(context).uri.path == '/teacher/review';
    final questionsSelected =
        GoRouter.maybeOf(context) != null &&
        GoRouterState.of(context).uri.path.startsWith('/teacher/questions');
    final mockSelected =
        GoRouter.maybeOf(context) != null &&
        GoRouterState.of(context).uri.path.startsWith('/teacher/mock-exams');
    final salesSelected =
        GoRouter.maybeOf(context) != null &&
        GoRouterState.of(context).uri.path.startsWith('/teacher/sales');
    return Material(
      color: context.appColors.surface,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const ShellWordmark(),
          const Divider(),
          const SizedBox(height: AppSpace.s3),
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpace.s6,
              bottom: AppSpace.s2,
            ),
            child: Text(
              assistant ? SalesCopy.assistantArea : 'Teacher area',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (assistant) ...[
            _NavTile(
              selected: salesSelected,
              icon: AppIcons.sales,
              title: SalesCopy.navLabel,
              trailing: const _SalesBadge(),
              onTap: () => _go(context, AppRoutes.teacherSalesRequests),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s2),
              child: Divider(),
            ),
            _NavTile(
              selected: false,
              icon: AppIcons.signOut,
              title: 'Sign out',
              onTap: () => unawaited(context.read<AuthCubit>().signOut()),
            ),
          ] else ...[
            _NavTile(
              selected:
                  !settingsSelected &&
                  !questionsSelected &&
                  !reviewSelected &&
                  !mockSelected &&
                  !salesSelected,
              icon: AppIcons.courseBuilder,
              title: 'Course builder',
              onTap: () => _go(context, '/teacher'),
            ),
            _NavTile(
              selected: settingsSelected,
              icon: AppIcons.settings,
              title: 'Settings',
              onTap: () => _go(context, '/teacher/settings'),
            ),
            _NavTile(
              selected: questionsSelected,
              icon: AppIcons.quiz,
              title: 'Questions',
              onTap: () => _go(context, '/teacher/questions'),
            ),
            _NavTile(
              selected: mockSelected,
              icon: AppIcons.mockExams,
              title: 'Mock exams',
              onTap: () => _go(context, '/teacher/mock-exams'),
            ),
            _NavTile(
              selected: reviewSelected,
              icon: AppIcons.reviewQueue,
              title: 'Review',
              trailing: const _ReviewBadge(),
              onTap: () => _go(context, '/teacher/review'),
            ),
            if (showSales)
              _NavTile(
                selected: salesSelected,
                icon: AppIcons.sales,
                title: SalesCopy.navLabel,
                trailing: const _SalesBadge(),
                onTap: () => _go(context, AppRoutes.teacherSalesRequests),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s2),
              child: Divider(),
            ),
            _NavTile(
              selected: false,
              icon: AppIcons.back,
              title: 'Back to app',
              onTap: () => _go(context, '/'),
            ),
          ],
        ],
      ),
    );
  }
}

/// A sidebar row styled like the student shell's destination pill.
class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s3),
      child: ListTile(
        selected: selected,
        selectedTileColor: colors.raised,
        selectedColor: colors.brand,
        iconColor: theme.colorScheme.onSurfaceVariant,
        textColor: theme.colorScheme.onSurface,
        minTileHeight: AppSize.touchTarget,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
        horizontalTitleGap: AppSpace.s3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: selected ? BorderSide(color: colors.line) : BorderSide.none,
        ),
        titleTextStyle: theme.textTheme.labelLarge?.copyWith(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
        leading: Icon(icon),
        title: Text(title),
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

class _BuilderPlaceholder extends StatelessWidget {
  const _BuilderPlaceholder();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpace.s6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s4,
      children: [
        Text(
          'Course builder',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const Text('Coming in the next step.'),
      ],
    ),
  );
}

class _ReviewBadge extends StatelessWidget {
  const _ReviewBadge();
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ReviewCountsCubit, ReviewCountsState>(
        builder: (context, state) {
          if (state.error != null) {
            return IconButton(
              tooltip: 'Retry review count',
              onPressed: () =>
                  unawaited(context.read<ReviewCountsCubit>().refresh()),
              icon: const Icon(AppIcons.retry),
            );
          }
          if (state.counts case final counts?) {
            return counts.total == 0
                ? const SizedBox.shrink()
                : Badge.count(count: counts.total);
          }
          return const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          );
        },
      );
}

/// Pending payment requests; hidden while loading, at zero and on error.
class _SalesBadge extends StatelessWidget {
  const _SalesBadge();

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<SalesCountCubit, SalesCountState>(
        builder: (context, state) => switch (state) {
          SalesCountLoaded(:final count) when count > 0 => Semantics(
            label: '$count ${SalesCopy.pendingBadgeLabel}',
            child: Badge.count(count: count),
          ),
          _ => const SizedBox.shrink(),
        },
      );
}
