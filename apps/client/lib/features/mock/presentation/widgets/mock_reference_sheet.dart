import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_east_client/core/math_render/math_text.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/shared/widgets/app_overlays.dart';

/// "Reference" button for the exam bar; opens the formula sheet.
class MockReferenceButton extends StatelessWidget {
  const MockReferenceButton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    // On a phone the word wraps mid-way beside the clock, so show an icon.
    if (AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
        AppLayout.compact) {
      return IconButton(
        onPressed: () => unawaited(showMockReferenceSheet(context)),
        tooltip: MockCopy.reference,
        color: colors.onExamBar,
        icon: const Icon(
          AppIcons.reference,
          semanticLabel: MockCopy.reference,
        ),
      );
    }
    return OutlinedButton(
      onPressed: () => unawaited(showMockReferenceSheet(context)),
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.onExamBar,
        side: BorderSide(color: colors.examBarRule),
        minimumSize: const Size(0, AppSize.examTimerButtonHeight),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s3),
      ),
      child: const Text(MockCopy.reference),
    );
  }
}

/// Bottom sheet on phones, dialog on wider screens.
Future<void> showMockReferenceSheet(BuildContext context) {
  final layout = AppLayout.forWidth(MediaQuery.sizeOf(context).width);
  if (layout == AppLayout.compact) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.s4,
          0,
          AppSpace.s4,
          AppSpace.s4,
        ),
        child: _ReferencePanel(onClose: () => Navigator.of(sheetContext).pop()),
      ),
    );
  }
  return showAppDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.overlay),
        side: BorderSide(color: dialogContext.appColors.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.dialogWidth),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s6),
          child: _ReferencePanel(
            onClose: () => Navigator.of(dialogContext).pop(),
          ),
        ),
      ),
    ),
  );
}

/// Title and Close stay in view; only the formulas scroll. (No `AlertDialog`:
/// it measures intrinsic baselines, which math widgets do not support.)
class _ReferencePanel extends StatelessWidget {
  const _ReferencePanel({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s3,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              MockCopy.referenceTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          TextButton(onPressed: onClose, child: const Text(MockCopy.close)),
        ],
      ),
      const Flexible(
        child: SingleChildScrollView(child: MockReferenceContent()),
      ),
    ],
  );
}

/// One heading with its formulas (`MathText` markup).
typedef _Group = (String heading, List<String> lines);

const List<_Group> _groups = [
  (
    'Circle',
    [
      r'Area: \(A = \pi r^2\)',
      r'Circumference: \(C = 2\pi r\)',
      r'Arc length: \(\frac{\theta}{360} \cdot 2\pi r\)',
      r'Sector area: \(\frac{\theta}{360} \cdot \pi r^2\)',
      r'There are \(360^\circ\) in a circle, which is \(2\pi\) radians.',
    ],
  ),
  (
    'Rectangle and triangle',
    [
      r'Rectangle area: \(A = lw\)',
      r'Triangle area: \(A = \frac{1}{2}bh\)',
      r'Pythagorean theorem: \(c^2 = a^2 + b^2\)',
      r'The angles of a triangle add up to \(180^\circ\).',
    ],
  ),
  (
    'Special right triangles',
    [
      r'30-60-90: sides \(x\), \(x\sqrt{3}\), \(2x\)',
      r'45-45-90: sides \(s\), \(s\), \(s\sqrt{2}\)',
    ],
  ),
  (
    'Volume',
    [
      r'Box: \(V = lwh\)',
      r'Cylinder: \(V = \pi r^2 h\)',
      r'Sphere: \(V = \frac{4}{3}\pi r^3\)',
      r'Cone: \(V = \frac{1}{3}\pi r^2 h\)',
      r'Pyramid: \(V = \frac{1}{3}lwh\)',
    ],
  ),
];

/// The formula list; scrolls inside the sheet or dialog that hosts it.
class MockReferenceContent extends StatelessWidget {
  const MockReferenceContent({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s4,
      children: [
        for (final (heading, lines) in _groups)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s2,
            children: [
              Text(heading, style: text.titleSmall),
              for (final line in lines) MathText(line),
            ],
          ),
      ],
    );
  }
}
