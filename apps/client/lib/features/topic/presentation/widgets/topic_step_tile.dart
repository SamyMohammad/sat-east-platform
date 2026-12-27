import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_hues.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_steps.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/shared/widgets/focus_ring.dart';
import 'package:sat_east_client/shared/widgets/icon_tile.dart';

/// What the current step's card says about itself.
enum TopicCurrentStatus {
  /// There is something to do now.
  upNext,

  /// The quiz opens again after a cooldown.
  opensLater,

  /// The quiz needs a review first.
  reviewNeeded,

  /// Waiting on something, with no button.
  waiting,
}

/// One step on the topic's path, in one of three forms:
///
/// * current: an open card with the step's `line` and `children`;
/// * done or open: one line (`line` is a summary) that opens `children` on
///   press, with its expanded state exposed to screen readers;
/// * locked: one line saying what unlocks it, not pressable.
///
/// A rail runs from the icon tile to the next step's tile unless [last].
/// Callers key the tile by step kind and state so a reload that moves the
/// current step does not keep stale open state.
class TopicStepTile extends StatefulWidget {
  const TopicStepTile({
    required this.icon,
    required this.hue,
    required this.title,
    required this.state,
    required this.line,
    required this.children,
    super.key,
    this.last = false,
    this.status = TopicCurrentStatus.upNext,
    this.strongLine = false,
    this.compact = false,
    this.showExpandedSummary = true,
  });

  final IconData icon;
  final SubjectHue hue;
  final String title;
  final TopicStepState state;
  final String line;
  final List<Widget> children;
  final bool last;
  final bool compact;

  /// A single handout already shows its page count in the expanded list.
  final bool showExpandedSummary;

  /// The status word of the current card.
  final TopicCurrentStatus status;

  /// Sets the current card's line in primary ink: it is the instruction.
  final bool strongLine;

  @override
  State<TopicStepTile> createState() => _TopicStepTileState();
}

class _TopicStepTileState extends State<TopicStepTile> {
  bool _open = false;
  bool _focused = false;
  bool _hovered = false;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final state = widget.state;
    const railStart = AppSpace.s3 + (AppSize.iconTile - AppSize.railWidth) / 2;
    final current = state == TopicStepState.current;
    return Padding(
      padding: EdgeInsets.only(bottom: widget.last ? 0 : AppSpace.s2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Behind the rail, so the rail is never hidden by a fill.
          if (current)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.background,
                  border: Border.all(
                    color: colors.brandLine,
                    width: AppStroke.strong,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
              ),
            )
          else if (_hovered)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
              ),
            ),
          // One line from this tile's bottom edge to the next tile's top edge.
          if (!widget.last)
            PositionedDirectional(
              start: railStart,
              top: _rowInset + AppSize.iconTile,
              bottom: -(AppSpace.s2 + AppSpace.s3),
              child: ExcludeSemantics(
                child: SizedBox(
                  width: AppSize.railWidth,
                  child: ColoredBox(
                    color: state == TopicStepState.done
                        ? colors.rail
                        : colors.line,
                  ),
                ),
              ),
            ),
          switch (state) {
            TopicStepState.current => _card(context),
            TopicStepState.locked => _row(context),
            TopicStepState.done || TopicStepState.open => _pressable(context),
          },
        ],
      ),
    );
  }

  /// The open card: the one place a primary button lives.
  Widget _card(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.s3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s3,
        children: [
          _StatusTile(icon: widget.icon, hue: widget.hue, state: widget.state),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Heading(
                  title: widget.title,
                  state: widget.state,
                  status: widget.status,
                  minHeight: AppSize.iconTile,
                ),
                const SizedBox(height: AppSpace.s2),
                Text(
                  widget.line,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: widget.strongLine ? colors.ink : colors.inkSecondary,
                  ),
                ),
                for (final child in widget.children) ...[
                  const SizedBox(height: AppSpace.s4),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  double get _rowInset => widget.compact ? AppSpace.s1 : AppSpace.s3;

  /// Finished steps show just the title and status while another is current.
  Widget _row(BuildContext context, {bool chevron = false}) {
    final colors = context.appColors;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpace.s3,
        vertical: _rowInset,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s3,
        children: [
          _StatusTile(icon: widget.icon, hue: widget.hue, state: widget.state),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSize.iconTile),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Heading(title: widget.title, state: widget.state),
                  if (!widget.compact && (!_open || widget.showExpandedSummary))
                    Text(
                      widget.line,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (chevron)
            ExcludeSemantics(
              child: SizedBox(
                height: AppSize.iconTile,
                child: AnimatedRotation(
                  turns: _open ? 0 : 0.5,
                  duration: AppMotion.resolve(context, AppMotion.state),
                  curve: AppMotion.standard,
                  child: Icon(
                    AppIcons.collapse,
                    size: AppSize.iconSmall,
                    color: colors.inkSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A done or open step: the row is a button that toggles `children`.
  Widget _pressable(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AppSpace.s3 + AppSize.iconTile + AppSpace.s3,
        end: AppSpace.s3,
        bottom: AppSpace.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s2,
        children: [
          if (widget.compact && widget.showExpandedSummary)
            Text(
              widget.line,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: context.appColors.inkSecondary,
              ),
            ),
          ...widget.children,
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          button: true,
          expanded: _open,
          child: FocusableActionDetector(
            mouseCursor: SystemMouseCursors.click,
            onShowHoverHighlight: (v) => setState(() => _hovered = v),
            onShowFocusHighlight: (v) => setState(() => _focused = v),
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  _toggle();
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: FocusRing(
                visible: _focused,
                borderRadius: AppRadius.card,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSize.touchTarget,
                  ),
                  child: _row(context, chevron: true),
                ),
              ),
            ),
          ),
        ),
        // A zero-duration AnimatedSize re-dirties itself during layout, so
        // reduced motion swaps the child without it.
        if (AppMotion.reduced(context))
          if (_open) body else const SizedBox.shrink()
        else
          AnimatedSize(
            duration: AppMotion.state,
            curve: AppMotion.standard,
            alignment: Alignment.topCenter,
            child: _open ? body : const SizedBox(width: double.infinity),
          ),
      ],
    );
  }
}

/// The step's title with its status: a word, or an icon and a word for the
/// current step.
class _Heading extends StatelessWidget {
  const _Heading({
    required this.title,
    required this.state,
    this.status = TopicCurrentStatus.upNext,
    this.minHeight = 0,
  });

  final String title;
  final TopicStepState state;
  final TopicCurrentStatus status;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final word = switch (state) {
      TopicStepState.done => TopicCopy.stepDone,
      TopicStepState.current => switch (status) {
        TopicCurrentStatus.upNext => TopicCopy.stepCurrent,
        TopicCurrentStatus.opensLater => TopicCopy.stepOpensLater,
        TopicCurrentStatus.reviewNeeded => TopicCopy.stepReviewNeeded,
        TopicCurrentStatus.waiting => TopicCopy.stepWaiting,
      },
      TopicStepState.locked => TopicCopy.stepLocked,
      TopicStepState.open => null,
    };
    final (icon, color) = switch (state) {
      TopicStepState.done => (null, colors.correct),
      TopicStepState.current => switch (status) {
        TopicCurrentStatus.upNext => (AppIcons.forward, colors.brand),
        TopicCurrentStatus.opensLater => (AppIcons.time, colors.inkSecondary),
        TopicCurrentStatus.reviewNeeded => (
          AppIcons.reviewQueue,
          colors.inkSecondary,
        ),
        TopicCurrentStatus.waiting => (AppIcons.time, colors.inkSecondary),
      },
      TopicStepState.open || TopicStepState.locked => (
        null,
        colors.inkTertiary,
      ),
    };
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpace.s2,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: state == TopicStepState.locked
                    ? colors.inkSecondary
                    : colors.ink,
              ),
            ),
          ),
        ),
        if (word != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpace.s1,
            children: [
              if (icon != null)
                Icon(icon, size: AppSize.iconStatus, color: color),
              Flexible(
                child: Text(
                  word,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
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
        colors.inkTertiary,
        colors.background,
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
                      color: colors.background,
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
