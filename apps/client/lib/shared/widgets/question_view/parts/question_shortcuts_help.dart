import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

class QuestionShortcutsHelp extends StatelessWidget {
  const QuestionShortcutsHelp._(this.lines);

  final List<String> lines;

  static Widget forActions({
    required int choiceCount,
    required bool canSelect,
    required bool canEliminate,
    required bool canMark,
    required bool canGoBack,
    required bool canGoNext,
    required bool typedAnswer,
    required String? primaryLabel,
  }) => QuestionShortcutsHelp._(
    linesFor(
      choiceCount: choiceCount,
      canSelect: canSelect,
      canEliminate: canEliminate,
      canMark: canMark,
      canGoBack: canGoBack,
      canGoNext: canGoNext,
      typedAnswer: typedAnswer,
      primaryLabel: primaryLabel,
    ),
  );

  /// The shortcut descriptions, also listed before a mock starts.
  static List<String> linesFor({
    required int choiceCount,
    required bool canSelect,
    required bool canEliminate,
    required bool canMark,
    required bool canGoBack,
    required bool canGoNext,
    required bool typedAnswer,
    required String? primaryLabel,
  }) {
    final (letters, digits) = switch (choiceCount) {
      0 || 1 => ('A', '1'),
      2 => ('A–B', '1–2'),
      3 => ('A–C', '1–3'),
      _ => ('A–D', '1–4'),
    };
    final lines = [
      if (choiceCount > 0 && canSelect) '$letters or $digits: Select an answer',
      if (choiceCount > 0 && canEliminate)
        'Shift + $letters: Cross out a choice',
      if (canMark) 'M: Mark for review',
      if (canGoBack) 'Left arrow: Back',
      if (canGoNext) 'Right arrow: Next',
      if (primaryLabel != null) 'Enter: $primaryLabel',
    ];
    if (lines.isEmpty) lines.add('No shortcuts for this question.');
    if (typedAnswer && (canMark || canGoBack || canGoNext)) {
      lines.add(
        'Navigation and review shortcuts work outside the answer field.',
      );
    }
    return lines;
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<void>(
    tooltip: 'Keyboard shortcuts',
    icon: const Icon(AppIcons.keyboard),
    itemBuilder: (context) => [
      PopupMenuItem<void>(
        enabled: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s2,
          children: [
            Text(
              'Keyboard shortcuts',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final line in lines)
              Text(line, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ],
  );
}
