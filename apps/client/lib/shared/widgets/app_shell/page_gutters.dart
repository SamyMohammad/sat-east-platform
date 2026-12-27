import 'package:flutter/widgets.dart';

import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Scroll padding shared by the student pages. Fixed controls use only the
/// horizontal inset so their scrollable body can use the full available height.
EdgeInsets pageGutters(BuildContext context, {bool horizontalOnly = false}) {
  final gutter = AppLayout.forWidth(MediaQuery.sizeOf(context).width).gutter;
  return EdgeInsets.symmetric(
    horizontal: gutter,
    vertical: horizontalOnly ? 0 : gutter,
  );
}
