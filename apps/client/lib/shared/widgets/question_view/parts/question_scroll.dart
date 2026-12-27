import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/practice_question_layout.dart';

class QuestionScroll extends StatefulWidget {
  const QuestionScroll({
    required this.gutters,
    required this.layout,
    required this.dockOverlapsBody,
    required this.child,
    super.key,
  });

  final EdgeInsets gutters;
  final AppLayout layout;
  final bool dockOverlapsBody;
  final Widget child;

  static bool isFieldVisible(BuildContext context) =>
      context.findAncestorStateOfType<_QuestionScrollState>()?._contains(
        context,
      ) ??
      false;

  @override
  State<QuestionScroll> createState() => _QuestionScrollState();
}

class _QuestionScrollState extends State<QuestionScroll> {
  final _viewport = GlobalKey();
  bool _moreBelow = false;
  bool _hasRemainingExtent = false;
  bool _measurementScheduled = false;

  void _measureAfterLayout() {
    if (_measurementScheduled) return;
    _measurementScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (mounted) _measure();
    });
    binding.ensureVisualUpdate();
  }

  void _measure() {
    if (_moreBelow != _hasRemainingExtent) {
      setState(() => _moreBelow = _hasRemainingExtent);
    }
    final onFeedbackHidden = PracticeQuestionLayout.feedbackVisibilityOf(
      context,
    );
    if (onFeedbackHidden == null) return;
    final targetContext = PracticeQuestionLayout.feedbackKeyOf(
      context,
    )?.currentContext;
    final viewport = _viewport.currentContext?.findRenderObject();
    final target = targetContext?.findRenderObject();
    var feedbackHidden = false;
    if (viewport is RenderBox &&
        viewport.hasSize &&
        target is RenderBox &&
        target.hasSize) {
      final visibleTop = viewport.localToGlobal(Offset.zero).dy;
      final visibleBottom = visibleTop + viewport.size.height - _coveredBottom;
      final top = target.localToGlobal(Offset.zero).dy;
      feedbackHidden =
          top >= visibleBottom || top + target.size.height <= visibleTop;
    }
    onFeedbackHidden(feedbackHidden);
  }

  bool _readMetrics(ScrollMetrics metrics, int depth) {
    if (depth != 0) return false;
    _hasRemainingExtent = metrics.extentAfter > AppSpace.s8 + 0.5;
    _measureAfterLayout();
    return false;
  }

  double get _coveredBottom => widget.dockOverlapsBody
      ? PracticeQuestionLayout.bottomInsetOf(context)
      : 0;

  bool _contains(BuildContext targetContext) {
    final viewport = _viewport.currentContext?.findRenderObject();
    final target = targetContext.findRenderObject();
    if (viewport is! RenderBox ||
        !viewport.hasSize ||
        target is! RenderBox ||
        !target.hasSize) {
      return false;
    }
    final visibleTop = viewport.localToGlobal(Offset.zero).dy;
    final visibleBottom = visibleTop + viewport.size.height - _coveredBottom;
    final top = target.localToGlobal(Offset.zero).dy;
    return top >= visibleTop && top + target.size.height <= visibleBottom;
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.layout == AppLayout.compact;
    final short = MediaQuery.sizeOf(context).height < 760;
    if (PracticeQuestionLayout.feedbackKeyOf(context) != null) {
      _measureAfterLayout();
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (event) => _readMetrics(event.metrics, event.depth),
          child: NotificationListener<ScrollNotification>(
            onNotification: (event) => _readMetrics(event.metrics, event.depth),
            child: SingleChildScrollView(
              key: _viewport,
              primary: true,
              padding:
                  widget.gutters +
                  EdgeInsets.fromLTRB(
                    compact ? AppSpace.s5 : AppSpace.s6,
                    compact || short ? AppSpace.s4 : AppSpace.s12,
                    compact ? AppSpace.s5 : AppSpace.s6,
                    AppSpace.s8 + _coveredBottom,
                  ),
              child: widget.child,
            ),
          ),
        ),
        if (_moreBelow)
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: _coveredBottom,
            child: IgnorePointer(
              child: Center(
                child: ColoredBox(
                  color: context.appColors.background,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.s3,
                      vertical: AppSpace.s1,
                    ),
                    child: Text(
                      'More below',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
