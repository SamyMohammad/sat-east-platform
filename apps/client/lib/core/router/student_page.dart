import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/router/student_shortcuts.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';

/// Owns the primary scroll position across the states of one student page.
class StudentPage extends StatefulWidget {
  const StudentPage({
    required this.router,
    required this.pageKey,
    required this.blocked,
    required this.child,
    super.key,
    this.usesSdkScrollViews = false,
  });

  final GoRouter router;
  final LocalKey pageKey;
  final bool Function() blocked;
  final Widget child;
  final bool usesSdkScrollViews;

  static bool isInScope(BuildContext context) =>
      context.findAncestorStateOfType<_StudentPageState>() != null;

  static bool acceptsInput(BuildContext context) =>
      context.findAncestorStateOfType<_StudentPageState>()?._active ?? false;

  @override
  State<StudentPage> createState() => _StudentPageState();
}

class _StudentPageState extends State<StudentPage> {
  final _scroll = ScrollController();
  final _sdkScrollables = <ScrollableState>[];

  bool get _active {
    final matches = widget.router.routerDelegate.currentConfiguration;
    return matches.isNotEmpty &&
        matches.last.pageKey == widget.pageKey &&
        ModalRoute.of(context)?.isCurrent == true &&
        !widget.blocked();
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_scrollByKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_scrollByKey);
    _scroll.dispose();
    super.dispose();
  }

  KeyEventResult _scrollByKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.pageUp &&
        key != LogicalKeyboardKey.pageDown &&
        key != LogicalKeyboardKey.home &&
        key != LogicalKeyboardKey.end) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        !_active ||
        editingText) {
      return KeyEventResult.ignored;
    }
    final position = _activePosition;
    if (position == null ||
        !position.hasContentDimensions ||
        !position.physics.shouldAcceptUserOffset(position)) {
      return KeyEventResult.ignored;
    }
    final target = switch (key) {
      LogicalKeyboardKey.home => position.minScrollExtent,
      LogicalKeyboardKey.end => position.maxScrollExtent,
      LogicalKeyboardKey.pageUp =>
        position.pixels - position.viewportDimension * 0.8,
      _ => position.pixels + position.viewportDimension * 0.8,
    }.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (AppMotion.reduced(context)) {
      position.jumpTo(target);
    } else {
      unawaited(
        position.animateTo(
          target,
          duration: AppMotion.press,
          curve: AppMotion.standard,
        ),
      );
    }
    return KeyEventResult.handled;
  }

  ScrollPosition? get _activePosition {
    if (_scroll.positions.length == 1) return _scroll.position;
    if (!widget.usesSdkScrollViews) return null;
    final focus = FocusManager.instance.primaryFocus?.context;
    final focusedScroll = focus == null ? null : Scrollable.maybeOf(focus);
    _sdkScrollables.removeWhere((scrollable) => !scrollable.mounted);
    if (focusedScroll != null && _sdkScrollables.contains(focusedScroll)) {
      return focusedScroll.position;
    }
    for (final scrollable in _sdkScrollables.reversed) {
      if (ModalRoute.of(scrollable.context)?.isCurrent == true &&
          scrollable.position.maxScrollExtent > 0) {
        return scrollable.position;
      }
    }
    return null;
  }

  bool _recordSdkScroll(ScrollMetricsNotification notification) {
    // Flutter's LicensePage owns its nested scroll controllers.
    final scrollable = Scrollable.maybeOf(notification.context);
    if (scrollable != null && notification.metrics.axis == Axis.vertical) {
      _sdkScrollables
        ..removeWhere((item) => !item.mounted || item == scrollable)
        ..add(scrollable);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => PrimaryScrollController(
    controller: _scroll,
    automaticallyInheritForPlatforms: const {},
    child: widget.usesSdkScrollViews
        ? NotificationListener<ScrollMetricsNotification>(
            onNotification: _recordSdkScroll,
            child: widget.child,
          )
        : widget.child,
  );
}
