import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/router/student_page.dart';

/// Reveals a laid-out target once per mounted page, waiting until that page is
/// on screen. Restored or user-driven scroll positions take priority over the
/// initial reveal. A target taller than the viewport is aligned by its top.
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

  // A covered page is not rebuilt when it shows again, so route changes retry.
  GoRouterDelegate? _routes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final routes = _handled ? null : GoRouter.maybeOf(context)?.routerDelegate;
    if (identical(routes, _routes)) return;
    _routes?.removeListener(_scheduleReveal);
    _routes = routes?..addListener(_scheduleReveal);
  }

  void _scheduleReveal() {
    if (!widget.ready || _handled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _reveal() {
    if (!mounted || _handled || !widget.ready) return;
    final visible = StudentPage.isInScope(context)
        ? StudentPage.acceptsInput(context)
        : ModalRoute.of(context)?.isCurrent != false;
    if (!visible) return;
    _finish();
    final target = _targetKey.currentContext;
    if (target == null) return;
    final position = Scrollable.of(target).position;
    if (position.pixels != position.minScrollExtent) return;
    final box = target.findRenderObject()! as RenderBox;
    final tall = box.size.height > position.viewportDimension;
    unawaited(
      Scrollable.ensureVisible(
        target,
        alignment: tall ? 0 : widget.alignment,
        alignmentPolicy: tall
            ? ScrollPositionAlignmentPolicy.explicit
            : widget.alignmentPolicy,
      ),
    );
  }

  void _finish() {
    _handled = true;
    _routes?.removeListener(_scheduleReveal);
    _routes = null;
  }

  @override
  void dispose() {
    _routes?.removeListener(_scheduleReveal);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _scheduleReveal();
    return NotificationListener<UserScrollNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) _finish();
        return false;
      },
      child: widget.builder(_targetKey),
    );
  }
}
