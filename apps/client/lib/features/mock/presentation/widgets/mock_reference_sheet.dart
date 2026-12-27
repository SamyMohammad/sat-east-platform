import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sat_east_client/core/math_render/math_text.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/shared/widgets/app_overlays.dart';

/// Holds whether the reference side panel is open, and the focus node of the
/// button that opens it. Esc closes the panel and returns focus there.
class MockReferenceHost extends StatefulWidget {
  const MockReferenceHost({required this.child, super.key});

  final Widget child;

  /// The open panel, or null when it is closed, there is no host, or the
  /// window is too narrow for it.
  static Widget? panelOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_ReferenceScope>();
    if (scope == null || !scope.open || !_fits(context)) return null;
    return _ReferenceSide(onClose: scope.host.close);
  }

  static bool _fits(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppSize.referencePanelFrom;

  @override
  State<MockReferenceHost> createState() => _MockReferenceHostState();
}

class _MockReferenceHostState extends State<MockReferenceHost> {
  final _node = FocusNode(
    debugLabel: 'MockReferenceHost',
    canRequestFocus: false,
    skipTraversal: true,
  );
  final buttonFocus = FocusNode(debugLabel: 'MockReferenceButton');
  bool _open = false;

  @override
  void dispose() {
    _node.dispose();
    buttonFocus.dispose();
    super.dispose();
  }

  void toggle() {
    if (_open) return close();
    setState(() => _open = true);
    // With focus elsewhere (the review page) Esc would never reach the host.
    if (!_node.hasFocus) buttonFocus.requestFocus();
  }

  void close() {
    setState(() => _open = false);
    buttonFocus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        !_open ||
        !MockReferenceHost._fits(context)) {
      return KeyEventResult.ignored;
    }
    close();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _node,
    onKeyEvent: _onKey,
    child: _ReferenceScope(host: this, open: _open, child: widget.child),
  );
}

class _ReferenceScope extends InheritedWidget {
  const _ReferenceScope({
    required this.host,
    required this.open,
    required super.child,
  });

  final _MockReferenceHostState host;
  final bool open;

  @override
  bool updateShouldNotify(_ReferenceScope oldWidget) => open != oldWidget.open;
}

/// "Reference" button for the exam bar. In a wide window it toggles the side
/// panel of the surrounding [MockReferenceHost]; otherwise it opens the sheet.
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
    final host = context
        .dependOnInheritedWidgetOfExactType<_ReferenceScope>()
        ?.host;
    return OutlinedButton(
      focusNode: host?.buttonFocus,
      onPressed: () {
        if (host != null && MockReferenceHost._fits(context)) {
          host.toggle();
        } else {
          unawaited(showMockReferenceSheet(context));
        }
      },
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

/// The non-modal panel beside the question.
class _ReferenceSide extends StatelessWidget {
  const _ReferenceSide({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return SizedBox(
      key: const ValueKey('mock-reference-panel'),
      width: AppSize.referencePanel,
      child: Material(
        color: colors.surface,
        shape: Border(left: BorderSide(color: colors.line)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s4),
          child: _ReferencePanel(onClose: onClose),
        ),
      ),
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
        constraints: const BoxConstraints(maxWidth: AppSize.referenceDialog),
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
        child: SingleChildScrollView(
          // The question beside the panel owns the primary scroll controller.
          primary: false,
          child: MockReferenceContent(),
        ),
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

/// The formula list, in two columns where they fit; scrolls inside the sheet,
/// dialog or panel that hosts it.
class MockReferenceContent extends StatelessWidget {
  const MockReferenceContent({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget column(List<_Group> groups) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s4,
      children: [
        for (final (heading, lines) in groups)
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
    return LayoutBuilder(
      builder: (context, constraints) {
        // Larger text needs wider columns.
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (constraints.maxWidth < AppSize.referenceTwoColumns * scale) {
          return column(_groups);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s6,
          children: [
            Expanded(child: column(_groups.sublist(0, 2))),
            Expanded(child: column(_groups.sublist(2))),
          ],
        );
      },
    );
  }
}
