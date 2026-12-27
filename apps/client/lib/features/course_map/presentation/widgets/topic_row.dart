import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_copy.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_marks.dart';
import 'package:sat_east_client/features/course_map/presentation/widgets/current_topic_card.dart';
import 'package:sat_east_client/features/course_map/presentation/widgets/topic_unlock.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/shared/widgets/app_chip.dart';
import 'package:sat_east_client/shared/widgets/focus_ring.dart';
import 'package:sat_east_client/shared/widgets/path_rail.dart';

/// Space above a row's disc; the unit rail starts from the first disc centre.
const double topicRowTop = AppSpace.s2;

/// One topic on the unit's path rail: disc, title, status line and, for the
/// current topic, the inline card with its step and topic action.
class TopicRow extends StatelessWidget {
  const TopicRow({
    required this.topic,
    required this.mark,
    super.key,
    this.step,
    this.justUnlocked = false,
    this.onUnlockComplete,
    this.accessApp,
    this.currentCardKey,
  });

  final MapTopic topic;
  final TopicMark mark;

  /// The current topic's step; only read when [mark] is current.
  final CurrentStep? step;
  final bool justUnlocked;
  final VoidCallback? onUnlockComplete;

  /// Access app: a locked-for-access topic is neutral, not a way to
  /// /activate (null follows [Env.isAccessApp]).
  final bool? accessApp;
  final Key? currentCardKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final locked = mark == TopicMark.locked;
    final current = mark == TopicMark.current;
    final reason = topic.lockReason;
    final isAccessApp = accessApp ?? Env.isAccessApp;
    final lockLine = !locked
        ? null
        : switch (reason) {
            PreviousQuiz(:final afterTitle) => CourseMapCopy.lockLine(
              afterTitle,
            ),
            NeedsAccess() =>
              isAccessApp
                  ? CourseMapCopy.notAvailable
                  : CourseMapCopy.activationNeeded,
            null => null,
          };
    final canActivate = !isAccessApp && locked && reason is NeedsAccess;
    final actionable = !current && (!locked || canActivate);
    void onTap() => canActivate
        ? context.go(AppRoutes.activate)
        : context.go(AppRoutes.topic(topic.id), extra: topic.title);

    final statusWord = switch (mark) {
      TopicMark.passed => CourseMapCopy.passed(topic.bestScorePct),
      TopicMark.current => CourseMapCopy.inProgress(step),
      TopicMark.open => CourseMapCopy.statusOpen,
      TopicMark.locked => CourseMapCopy.statusLocked,
    };

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpace.s2),
        Text(
          topic.title,
          style: locked
              ? theme.textTheme.bodyLarge?.copyWith(
                  color: colors.inkSecondary,
                  fontWeight: FontWeight.w500,
                )
              : theme.textTheme.titleMedium?.copyWith(color: colors.ink),
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: AppSpace.s1),
        Wrap(
          spacing: AppSpace.s3,
          runSpacing: AppSpace.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Status(mark: mark, word: statusWord),
            if (lockLine != null)
              Text(
                lockLine,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
            if (topic.isFreePreview)
              const AppChip(label: CourseMapCopy.freeChip),
            if (topic.isDraft) const AppChip(label: CourseMapCopy.draftChip),
          ],
        ),
      ],
    );

    final row = Padding(
      padding: const EdgeInsets.only(top: topicRowTop, bottom: AppSpace.s4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PathRailDisc(
            state: switch (mark) {
              TopicMark.passed => PathDiscState.passed,
              TopicMark.current => PathDiscState.current,
              TopicMark.open => PathDiscState.open,
              TopicMark.locked => PathDiscState.locked,
            },
            label: topic.sortLabel,
          ),
          const SizedBox(width: AppSpace.s4),
          Expanded(
            child: current
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ExcludeSemantics(child: header),
                      const SizedBox(height: AppSpace.s3),
                      CurrentTopicCard(
                        key: currentCardKey,
                        topicId: topic.id,
                        topicTitle: topic.title,
                        step: step,
                      ),
                    ],
                  )
                : header,
          ),
          if (actionable)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s2),
              child: Icon(AppIcons.next, color: colors.inkTertiary),
            ),
        ],
      ),
    );

    // The header is hidden from semantics, so the label must carry
    // everything a sighted user sees: status, the lock reason and the chip.
    final label = [
      '${topic.sortLabel} ${topic.title}',
      statusWord,
      ?lockLine,
      if (topic.isFreePreview) CourseMapCopy.freeChip,
      if (topic.isDraft) CourseMapCopy.draftChip,
    ].join(', ');

    return TopicUnlock(
      active: justUnlocked,
      discTop: topicRowTop,
      onComplete: onUnlockComplete,
      child: current
          // The card keeps its own semantics so its action stays reachable.
          ? Semantics(container: true, label: label, child: row)
          : Semantics(
              container: true,
              label: label,
              button: actionable,
              enabled: actionable,
              excludeSemantics: true,
              onTap: actionable ? onTap : null,
              child: actionable
                  ? FocusRingScope(
                      child: InkWell(onTap: onTap, child: row),
                    )
                  : row,
            ),
    );
  }
}

/// Status icon and word; the word always carries the meaning.
class _Status extends StatelessWidget {
  const _Status({required this.mark, required this.word});

  final TopicMark mark;
  final String word;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final (icon, color) = switch (mark) {
      TopicMark.passed => (AppIcons.correct, colors.correct),
      TopicMark.locked => (AppIcons.locked, colors.inkTertiary),
      TopicMark.open => (AppIcons.unselected, colors.inkSecondary),
      TopicMark.current => (null, colors.inkSecondary),
    };
    final text = Text(
      word,
      style:
          (icon == null
                  ? theme.textTheme.bodySmall
                  : theme.textTheme.labelLarge)
              ?.copyWith(color: color),
    );
    if (icon == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppSize.iconStatus, color: color),
        const SizedBox(width: AppSpace.s1),
        Flexible(child: text),
      ],
    );
  }
}
