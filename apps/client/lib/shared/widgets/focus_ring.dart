import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Keyboard focus outline, painted outside the child with a small gap.
class FocusRing extends StatelessWidget {
  const FocusRing({
    required this.visible,
    required this.borderRadius,
    required this.child,
    super.key,
    this.inset = 0,
  });

  final bool visible;
  final double borderRadius;
  final Widget child;
  final double inset;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: visible
          ? FocusRingPainter(
              color: context.appColors.brandLine,
              borderRadius: borderRadius,
              inset: inset,
            )
          : null,
      child: child,
    );
  }
}

class FocusRingPainter extends CustomPainter {
  const FocusRingPainter({
    required this.color,
    required this.borderRadius,
    this.inset = 0,
  });

  final Color color;
  final double inset;
  final double borderRadius;

  static const double _outset = AppStroke.focusGap + AppStroke.focusRing / 2;

  /// Centre line of the ring stroke for a child of [size].
  static Rect ringRect(Size size) => (Offset.zero & size).inflate(_outset);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        ringRect(size).deflate(inset),
        Radius.circular(borderRadius + _outset),
      ),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppStroke.focusRing,
    );
  }

  @override
  bool shouldRepaint(FocusRingPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.inset != inset;
}

/// Draws a ring for an existing interactive descendant without adding a stop.
class FocusRingScope extends StatefulWidget {
  const FocusRingScope({required this.child, this.inset = 0, super.key});

  final Widget child;
  final double inset;

  @override
  State<FocusRingScope> createState() => _FocusRingScopeState();
}

class _FocusRingScopeState extends State<FocusRingScope> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onFocusChange: (focused) => setState(() => _focused = focused),
    child: FocusRing(
      visible: _focused,
      borderRadius: AppRadius.control,
      inset: widget.inset,
      child: widget.child,
    ),
  );
}
