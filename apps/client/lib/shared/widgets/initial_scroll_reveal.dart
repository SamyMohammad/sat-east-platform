import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/router/student_page.dart';

/// Reveals a laid-out target once per mounted page. Restored or user-driven
/// scroll positions take priority over the initial reveal.
class InitialScrollReveal extends StatefulWidget {
  const InitialScrollReveal({
    required this.ready,
    required this.builder,
    super.key,
    this.alignment = 0,
    this.alignmentPolicy = ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
  });

  final bool ready;
  final Widget Function(GlobalKey targetKey) builder;
  final double alignment;
  final ScrollPositionAlignmentPolicy alignmentPolicy;

  @override
  State<InitialScrollReveal> createState() => _InitialScrollRevealState();
}

class _InitialScrollRevealState extends State<InitialScrollReveal> {
  final GlobalKey _targetKey = GlobalKey();
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    if (widget.ready && !_handled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _handled || !widget.ready) return;
        _handled = true;
        final target = _targetKey.currentContext;
        final visible = StudentPage.isInScope(context)
            ? StudentPage.acceptsInput(context)
            : ModalRoute.of(context)?.isCurrent != false;
        if (target == null || !visible) return;
        final position = Scrollable.of(target).position;
        if (position.pixels != position.minScrollExtent) return;
        unawaited(
          Scrollable.ensureVisible(
            target,
            alignment: widget.alignment,
            alignmentPolicy: widget.alignmentPolicy,
          ),
        );
      });
    }
    return NotificationListener<UserScrollNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) _handled = true;
        return false;
      },
      child: widget.builder(_targetKey),
    );
  }
}
