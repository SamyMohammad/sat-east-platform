import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';

class ShellReadingScroll extends StatelessWidget {
  const ShellReadingScroll({
    required this.child,
    this.maxWidth = AppSize.readingColumn,
    this.alignment = Alignment.topCenter,
    this.horizontalOnly = true,
    super.key,
  });

  final Widget child;
  final double maxWidth;
  final Alignment alignment;
  final bool horizontalOnly;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final gutters = pageGutters(context, horizontalOnly: horizontalOnly);
      return SingleChildScrollView(
        primary: true,
        padding: gutters,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight
                ? math.max(0, constraints.maxHeight - gutters.vertical)
                : 0,
          ),
          child: Align(
            alignment: alignment,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s4),
                child: child,
              ),
            ),
          ),
        ),
      );
    },
  );
}
