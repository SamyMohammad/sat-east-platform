import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/theme/app_motion.dart';

/// Keeps the scroll clearance in sync with the pinned dock's rendered height.
class PracticeQuestionLayout extends StatefulWidget {
  const PracticeQuestionLayout({
    required this.body,
    required this.dock,
    required this.questionId,
    super.key,
  });

  final Widget body;
  final Widget Function(VoidCallback? revealFeedback) dock;
  final String questionId;

  static double bottomInsetOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_PracticeDockInset>()
          ?.height ??
      0;

  static GlobalKey? feedbackKeyOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_PracticeDockInset>()?.feedbackKey;

  static ValueChanged<bool>? feedbackVisibilityOf(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<_PracticeDockInset>()
          ?.onFeedbackHidden;

  @override
  State<PracticeQuestionLayout> createState() => _PracticeQuestionLayoutState();
}

class _PracticeQuestionLayoutState extends State<PracticeQuestionLayout> {
  final GlobalKey _feedbackKey = GlobalKey();
  double _dockHeight = 0;
  bool _feedbackHidden = false;

  @override
  void didUpdateWidget(PracticeQuestionLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.questionId != widget.questionId) _feedbackHidden = false;
  }

  void _updateFeedbackVisibility(bool hidden) {
    if (mounted && hidden != _feedbackHidden) {
      setState(() => _feedbackHidden = hidden);
    }
  }

  void _revealFeedback() {
    final target = _feedbackKey.currentContext;
    if (target == null) return;
    unawaited(
      Scrollable.ensureVisible(
        target,
        duration: AppMotion.resolve(context, AppMotion.enter),
        curve: AppMotion.standard,
      ),
    );
  }

  void _resizeDock(double height) {
    if (!mounted || height == _dockHeight) return;
    setState(() => _dockHeight = height);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      _PracticeDockInset(
        height: _dockHeight,
        feedbackKey: _feedbackKey,
        onFeedbackHidden: _updateFeedbackVisibility,
        child: widget.body,
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: _DockMeasure(
          onHeight: _resizeDock,
          child: widget.dock(_feedbackHidden ? _revealFeedback : null),
        ),
      ),
    ],
  );
}

class _PracticeDockInset extends InheritedWidget {
  const _PracticeDockInset({
    required this.height,
    required this.feedbackKey,
    required this.onFeedbackHidden,
    required super.child,
  });

  final double height;
  final GlobalKey feedbackKey;
  final ValueChanged<bool> onFeedbackHidden;

  @override
  bool updateShouldNotify(_PracticeDockInset oldWidget) =>
      height != oldWidget.height;
}

class _DockMeasure extends SingleChildRenderObjectWidget {
  const _DockMeasure({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _DockMeasureBox(onHeight);

  @override
  void updateRenderObject(BuildContext context, _DockMeasureBox renderObject) {
    renderObject.onHeight = onHeight;
  }
}

class _DockMeasureBox extends RenderProxyBox {
  _DockMeasureBox(this.onHeight);

  ValueChanged<double> onHeight;
  double? _lastHeight;

  @override
  void performLayout() {
    super.performLayout();
    if (_lastHeight == size.height) return;
    final height = _lastHeight = size.height;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}
