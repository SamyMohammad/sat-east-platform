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

/// One step on the topic's path, in one of three forms:
///
/// * current: an open card with the step's [line] and [children];
/// * done or open: one line ([line] is a summary) that opens [children] on
///   press, with its expanded state exposed to screen readers;
/// * locked: one line saying what unlocks it, not pressable.
///
/// A rail joins the icon tile to the next step's tile unless [last]. Callers
/// key the tile by step kind and state so a reload that moves the current step
/// does not keep stale open state.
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
  });

  final IconData icon;
  final SubjectHue hue;
  final String title;
  final TopicStepState state;
  final String line;
  final List<Widget> children;
  final bool last;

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
    return Stack(
      children: [
        if (!widget.last)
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
          padding: EdgeInsets.only(bottom: widget.last ? 0 : AppSpace.s2),
          child: switch (state) {
            TopicStepState.current => _card(context),
            TopicStepState.locked => _row(context),
            TopicStepState.done || TopicStepState.open => _pressable(context),
          },
        ),
      ],
    );
  }

  /// The open card: the one place a primary button lives.
  Widget _card(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.brandWash,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.brandLine),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s3,
          children: [
            _StatusTile(
              icon: widget.icon,
              hue: widget.hue,
              state: widget.state,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.s2,
                children: [
                  _Heading(
                    title: widget.title,
                    state: widget.state,
                    minHeight: AppSize.iconTile,
                  ),
                  Text(
                    widget.line,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                  ...widget.children,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A one-line row: title and status word, then the line beneath.
  Widget _row(BuildContext context, {bool chevron = false}) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.s3),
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
    final colors = context.appColors;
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
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _hovered ? colors.brandWash : null,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                    child: _row(context, chevron: true),
                  ),
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.resolve(context, AppMotion.state),
          curve: AppMotion.standard,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpace.s3 + AppSize.iconTile + AppSpace.s3,
                    end: AppSpace.s3,
                    bottom: AppSpace.s3,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpace.s2,
                    children: widget.children,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// The step's title with its status word: "Up next", "Done" or "Locked".
class _Heading extends StatelessWidget {
  const _Heading({
    required this.title,
    required this.state,
    this.minHeight = 0,
  });

  final String title;
  final TopicStepState state;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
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
        if (status != null)
          Text(
            status,
            style: theme.textTheme.labelMedium?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w600,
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
