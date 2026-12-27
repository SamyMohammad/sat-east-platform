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
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/access_notice.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/cubit/skills_cubit.dart';
import 'package:sat_east_client/features/skills/presentation/cubit/skills_state.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';
import 'package:sat_east_client/features/skills/presentation/skills_layout.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/costly_skill_block.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/domain_radar_card.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/mastery_trend_chart.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/missed_answers_section.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skill_row.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skills_head.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skills_section.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/topic_level_row.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

class SkillsScreen extends StatelessWidget {
  const SkillsScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) {
      final cubit = getIt<SkillsCubit>();
      unawaited(cubit.load());
      return cubit;
    },
    child: const SkillsView(),
  );
}

/// Reads [SkillsCubit] from context (testable with a mock cubit).
class SkillsView extends StatelessWidget {
  const SkillsView({super.key, this.accessApp});

  /// Access app: no activation or browse actions (null follows
  /// `Env.isAccessApp`).
  final bool? accessApp;

  void _onResume(BuildContext context) {
    final cubit = context.read<SkillsCubit>();
    if (cubit.state case SkillsFailed(
      error: AppError(
        code: ErrorCodes.notEnrolled || ErrorCodes.accessExpired,
      ),
    )) {
      unawaited(cubit.refresh());
    }
  }

  @override
  Widget build(BuildContext context) => RouteRefreshListener(
    location: AppRoutes.skills,
    refreshOnReselect: true,
    onRefresh: () => unawaited(context.read<SkillsCubit>().retry()),
    onResume: accessApp ?? Env.isAccessApp ? () => _onResume(context) : null,
    child: BlocBuilder<SkillsCubit, SkillsState>(
      builder: (context, state) => switch (state) {
        SkillsLoading() => const _Page(
          main: [
            AppSkeleton(label: 'Loading the skill that costs the most'),
            AppSkeleton(label: 'Loading missed answers'),
            AppSkeleton(label: 'Loading domain mastery'),
            AppSkeleton(label: 'Loading weekly mastery'),
            AppSkeleton(label: 'Loading all skills'),
          ],
        ),
        SkillsLoaded(
          :final overview,
          :final practiceOpen,
          :final lockedTopics,
        ) =>
          _Loaded(
            overview: overview,
            practiceOpen: practiceOpen,
            lockedTopics: lockedTopics,
          ),
        SkillsEmpty() => const _Empty(),
        SkillsFailed(:final error) => _Failed(
          error: error,
          accessApp: accessApp ?? Env.isAccessApp,
        ),
      },
    ),
  );
}

/// One scroll view for the whole page (the radar scrolls to a domain heading,
/// which must exist even off screen): the head, then [main] and the [side]
/// widgets side by side from [SkillsLayout.twoColumnWidth], or stacked below
/// it. [side] gets whether the page is wide enough for two columns.
class _Page extends StatelessWidget {
  const _Page({
    required this.main,
    this.side = _noSide,
    this.summary,
    this.footer,
  });

  final List<Widget> main;
  final List<Widget> Function({required bool wide}) side;
  final SkillsSummary? summary;
  final Widget Function({required bool wide})? footer;

  static List<Widget> _noSide({required bool wide}) => const [];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final gutters = pageGutters(context);
      final wide =
          constraints.maxWidth - gutters.horizontal >=
          SkillsLayout.twoColumnWidth;
      final side = this.side(wide: wide);
      final split = wide && side.isNotEmpty;
      return SingleChildScrollView(
        primary: true,
        padding:
            gutters +
            EdgeInsets.fromLTRB(
              wide ? AppSpace.s8 : AppSpace.s4,
              0,
              wide ? AppSpace.s8 : AppSpace.s4,
              AppSpace.s8,
            ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: split ? AppSize.wideColumn : AppSize.readingColumn,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkillsHead(wide: wide, summary: summary),
                if (split)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpace.s12,
                    children: [
                      Expanded(
                        flex: SkillsLayout.mainFlex,
                        child: _Stack(children: main),
                      ),
                      Expanded(
                        flex: SkillsLayout.sideFlex,
                        child: _Stack(children: side),
                      ),
                    ],
                  )
                else
                  _Stack(children: [...main, ...side]),
                if (footer case final footer?) footer(wide: split),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Stack extends StatelessWidget {
  const _Stack({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );
}

class _Loaded extends StatefulWidget {
  const _Loaded({
    required this.overview,
    required this.practiceOpen,
    required this.lockedTopics,
  });

  final SkillsOverview overview;
  final Set<String> practiceOpen;
  final Set<String> lockedTopics;

  @override
  State<_Loaded> createState() => _LoadedState();
}

class _LoadedState extends State<_Loaded> {
  /// One key per domain heading in the skills list, so the radar can scroll
  /// to it.
  final Map<String, GlobalKey> _headingKeys = {};

  GlobalKey _keyFor(String domain) =>
      _headingKeys.putIfAbsent(domain, GlobalKey.new);

  void _scrollTo(String domain) {
    final target = _headingKeys[domain]?.currentContext;
    if (target == null) return;
    unawaited(
      Scrollable.ensureVisible(
        target,
        duration: AppMotion.resolve(context, AppMotion.enter),
        curve: AppMotion.emphasized,
      ),
    );
  }

  /// "Focus next": practise the domain's weak skill when one has an open
  /// topic, otherwise show the domain's skills.
  void _focus(String domain) {
    final overview = widget.overview;
    final inDomain = {
      for (final s in overview.skills)
        if (s.domain == domain) s.code,
    };
    final weak = overview
        .openWeak(widget.lockedTopics)
        .where((w) => inDomain.contains(w.code));
    if (weak.isEmpty) {
      _scrollTo(domain);
    } else {
      context.go(_practiceRoute(weak.first.topicId));
    }
  }

  String _practiceRoute(String topicId) => widget.practiceOpen.contains(topicId)
      ? AppRoutes.practice(topicId)
      : AppRoutes.topic(topicId);

  /// The open topic a skill leads to; null when none is known.
  String? _linkedTopic(String code) =>
      widget.overview.practiseTopicFor(code, locked: widget.lockedTopics);

  @override
  Widget build(BuildContext context) {
    final overview = widget.overview;
    final costly = overview.skills.costliest;
    return _Page(
      summary: overview.summary,
      main: [
        if (costly != null)
          CostlySkillBlock(
            key: const ValueKey('skills-costly'),
            skill: costly,
            topicId: _linkedTopic(costly.code),
            routeForPractice: _practiceRoute,
            // The server lists weak skills weakest first.
            weakest: overview.openWeak(widget.lockedTopics).firstOrNull,
          ),
        MissedAnswersSection(
          skills: overview.skills,
          topicForSkill: _linkedTopic,
        ),
        if (overview.domains.isNotEmpty)
          DomainRadarCard(
            domains: overview.domains,
            strongAt: overview.summary.strongAt,
            onSelectDomain: _scrollTo,
            onFocusDomain: _focus,
          ),
      ],
      // In two columns the trend opens the side column, so it takes the
      // strong rule the costly block has in the main one.
      side: ({required wide}) => [
        MasteryTrendSection(
          trend: overview.trend,
          summary: overview.summary,
          rule: wide ? SkillsSectionRule.strong : SkillsSectionRule.thin,
        ),
        _SkillsByDomain(
          skills: overview.skills,
          headingKey: _keyFor,
          topicForSkill: _linkedTopic,
        ),
      ],
      footer: overview.topics.isEmpty
          ? null
          : ({required wide}) => _Topics(
              topics: overview.topics,
              lockedTopics: widget.lockedTopics,
              wide: wide,
            ),
    );
  }
}

class _SkillsByDomain extends StatelessWidget {
  const _SkillsByDomain({
    required this.skills,
    required this.headingKey,
    required this.topicForSkill,
  });

  final List<SkillMastery> skills;
  final GlobalKey Function(String domain) headingKey;
  final String? Function(String code) topicForSkill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final domains = <String, List<SkillMastery>>{};
    for (final skill in skills) {
      domains.putIfAbsent(skill.domain, () => []).add(skill);
    }
    return SkillsSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SkillsSectionTitle(SkillsCopy.skillsTitle),
          if (skills.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s2),
              child: Text(
                SkillsCopy.noSkills,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
            ),
          for (final MapEntry(:key, :value) in domains.entries) ...[
            // Domain subheads stay: the radar scrolls to them.
            Padding(
              key: headingKey(key),
              padding: const EdgeInsets.only(top: AppSpace.s4),
              child: Semantics(
                header: true,
                child: Text(
                  key,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.inkSecondary,
                  ),
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
            for (final skill in value)
              SkillRow(
                key: ValueKey(skill.code),
                skill: skill,
                topicId: topicForSkill(skill.code),
              ),
          ],
        ],
      ),
    );
  }
}

class _Topics extends StatelessWidget {
  const _Topics({
    required this.topics,
    required this.lockedTopics,
    required this.wide,
  });

  final List<TopicLevel> topics;
  final Set<String> lockedTopics;
  final bool wide;

  Widget _row(TopicLevel topic) => TopicLevelRow(
    key: ValueKey(topic.topicId),
    topic: topic,
    locked: lockedTopics.contains(topic.topicId),
  );

  @override
  Widget build(BuildContext context) => SkillsSection(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SkillsSectionTitle(SkillsCopy.topicsTitle),
        const SizedBox(height: AppSpace.s1),
        if (wide)
          for (var i = 0; i < topics.length; i += 2)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.s12,
              children: [
                Expanded(child: _row(topics[i])),
                Expanded(
                  child: i + 1 < topics.length
                      ? _row(topics[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            )
        else
          for (final topic in topics) _row(topic),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => _Page(
    main: [
      EmptyState(
        illustration: AppIllustrationName.emptyCourses,
        title: SkillsCopy.emptyTitle,
        message: SkillsCopy.emptyBody,
        actionLabel: SkillsCopy.emptyAction,
        onAction: () => context.go(AppRoutes.courses),
      ),
    ],
  );
}

class _Failed extends StatelessWidget {
  const _Failed({required this.error, required this.accessApp});

  final AppError error;
  final bool accessApp;

  @override
  Widget build(BuildContext context) => _Page(
    main: [
      switch (error.code) {
        ErrorCodes.notEnrolled ||
        ErrorCodes.accessExpired when accessApp => AccessNotice(
          expired: error.code == ErrorCodes.accessExpired,
          onCheckAgain: () => unawaited(context.read<SkillsCubit>().retry()),
        ),
        ErrorCodes.notEnrolled => EmptyState(
          title: SkillsCopy.notEnrolledTitle,
          message: SkillsCopy.notEnrolledBody,
          actionLabel: SkillsCopy.activateAction,
          onAction: () => context.go(AppRoutes.activate),
          secondaryActionLabel: SkillsCopy.browseAction,
          onSecondaryAction: () => context.go(AppRoutes.catalogue),
        ),
        ErrorCodes.accessExpired => EmptyState(
          title: SkillsCopy.expiredTitle,
          message: SkillsCopy.expiredBuyBody,
          actionLabel: SkillsCopy.browseAction,
          onAction: () => context.go(AppRoutes.catalogue),
          secondaryActionLabel: SkillsCopy.activateAction,
          onSecondaryAction: () => context.go(AppRoutes.activate),
        ),
        final code => ErrorRetry(
          title: SkillsCopy.errorTitle,
          message: SkillsCopy.errorBody(code),
          onRetry: () => unawaited(context.read<SkillsCubit>().retry()),
        ),
      },
    ],
  );
}
