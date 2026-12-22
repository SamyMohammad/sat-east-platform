import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Reading-width scroll column for the loading, failure and summary states of
/// the practice and review screens.
class PracticeStatusContent extends StatelessWidget {
  const PracticeStatusContent({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSize.readingColumn),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.s4),
        child: child,
      ),
    ),
  );
}
