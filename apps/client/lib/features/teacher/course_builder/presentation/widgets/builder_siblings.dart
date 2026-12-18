import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/shell/teacher_animated_rows.dart';

class BuilderSiblings<T> extends StatelessWidget {
  const BuilderSiblings({
    required this.kind,
    required this.parentId,
    required this.busy,
    required this.children,
    required this.idOf,
    required this.row,
    this.reorderEnabled = true,
    this.disabledHint,
    super.key,
  });
  final NodeKind kind;
  final String parentId;
  final bool busy;
  final List<T> children;
  final String Function(T) idOf;
  final Widget Function(T, int, Widget) row;

  /// False switches drag off, e.g. on a filtered list whose indexes are not
  /// the full sibling order. [disabledHint] then explains why on the handle.
  final bool reorderEnabled;
  final String? disabledHint;

  Widget _handle(BuildContext context, String id) {
    final grip = _Grip(id: id, reorderEnabled: reorderEnabled);
    return !reorderEnabled && disabledHint != null
        ? Tooltip(message: disabledHint, child: grip)
        : grip;
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CourseBuilderCubit>();
    final ids = children.map(idOf).toList();
    void reorder(int oldIndex, int newIndex) {
      if (busy || !reorderEnabled) {
        return;
      }
      if (oldIndex == newIndex) {
        return;
      }
      final next = [...ids];
      next.insert(newIndex, next.removeAt(oldIndex));
      unawaited(cubit.reorder(kind, parentId, next));
    }

    return TeacherAnimatedRows(
      layoutBuilder: (context, rows) => IgnorePointer(
        // Outgoing rows temporarily shift the indexes used by drag handles.
        ignoring: rows.length != children.length,
        child: ReorderableListView(
          key: ValueKey('siblings-${kind.name}-$parentId'),
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: (oldIndex, newIndex) {
            if (rows.length == children.length) reorder(oldIndex, newIndex);
          },
          children: rows,
        ),
      ),
      children: [
        for (var index = 0; index < children.length; index++)
          KeyedSubtree(
            key: ValueKey(ids[index]),
            child: _RowReveal(
              child: row(
                children[index],
                index,
                ReorderableDragStartListener(
                  index: index,
                  enabled: !busy && reorderEnabled,
                  child: _handle(context, ids[index]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Tells the row's drag handle whether the row is hovered or has keyboard
/// focus inside it, so the handle can fade in (and stay put when hidden).
class _RowReveal extends StatefulWidget {
  const _RowReveal({required this.child});
  final Widget child;
  @override
  State<_RowReveal> createState() => _RowRevealState();
}

class _RowRevealState extends State<_RowReveal> {
  var _hover = false;
  var _focus = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => _focus = focused),
      child: _RevealScope(active: _hover || _focus, child: widget.child),
    ),
  );
}

class _RevealScope extends InheritedWidget {
  const _RevealScope({required this.active, required super.child});
  final bool active;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RevealScope>()?.active ??
      false;

  @override
  bool updateShouldNotify(_RevealScope oldWidget) => active != oldWidget.active;
}

/// The grip. With a mouse it shows on row hover or focus; without one
/// (touch) it is always visible. Hidden by opacity so layout never shifts,
/// and its semantics stay.
class _Grip extends StatefulWidget {
  const _Grip({required this.id, required this.reorderEnabled});
  final String id;
  final bool reorderEnabled;
  @override
  State<_Grip> createState() => _GripState();
}

class _GripState extends State<_Grip> {
  late final MouseTracker _tracker = RendererBinding.instance.mouseTracker;

  @override
  void initState() {
    super.initState();
    _tracker.addListener(_onMouse);
  }

  @override
  void dispose() {
    _tracker.removeListener(_onMouse);
    super.dispose();
  }

  void _onMouse() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final visible = !_tracker.mouseIsConnected || _RevealScope.of(context);
    return AnimatedOpacity(
      key: ValueKey('grip-${widget.id}'),
      opacity: visible ? 1 : 0,
      duration: AppMotion.resolve(context, AppMotion.state),
      alwaysIncludeSemantics: true,
      child: Semantics(
        label: 'Drag to reorder',
        enabled: widget.reorderEnabled,
        child: SizedBox(
          width: AppSpace.s8,
          height: AppSize.touchTarget,
          child: Icon(
            AppIcons.drag,
            size: AppSize.iconSmall,
            color: widget.reorderEnabled
                ? context.appColors.inkTertiary
                : context.appColors.line,
          ),
        ),
      ),
    );
  }
}
