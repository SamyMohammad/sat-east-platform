import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/math_render/math_text.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_reference_sheet.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/exam_bar.dart';

Future<void> _pump(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: Center(child: MockReferenceButton())),
    ),
  );
}

void main() {
  testWidgets('MCK-01: reference opens as a bottom sheet on a phone', (
    tester,
  ) async {
    await _pump(tester, 360);
    await tester.tap(find.byTooltip(MockCopy.reference));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text(MockCopy.referenceTitle), findsOneWidget);
    expect(find.byType(MathText), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(MockCopy.close));
    await tester.pumpAndSettle();
    expect(find.text(MockCopy.referenceTitle), findsNothing);
  });

  testWidgets('MCK-01: reference opens as a dialog on wide screens', (
    tester,
  ) async {
    await _pump(tester, 1280);
    await tester.tap(find.text(MockCopy.reference));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text(MockCopy.referenceTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(MockCopy.close));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('MCK-01: a phone exam bar never wraps Reference', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ExamBar(
            title: 'Module 1',
            shortTitle: 'Module 1',
            subtitle: '22 questions',
            remaining: const Duration(minutes: 35),
            timeBudget: const Duration(minutes: 35),
            warning: false,
            timerHidden: false,
            compact: true,
            trailing: const MockReferenceButton(),
            shortcutsHelp: IconButton(
              onPressed: () {},
              icon: const Icon(AppIcons.keyboard),
            ),
            leaveLabel: MockCopy.leaveButton,
            onLeave: () {},
          ),
        ),
      ),
    );

    expect(find.text(MockCopy.reference), findsNothing);
    final button = find.ancestor(
      of: find.byIcon(AppIcons.reference),
      matching: find.byType(IconButton),
    );
    expect(tester.getSize(button), const Size.square(AppSize.touchTarget));
    expect(find.bySemanticsLabel(MockCopy.reference), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MCK-01: reference lists the formula groups', (tester) async {
    await _pump(tester, 1280);
    await tester.tap(find.text(MockCopy.reference));
    await tester.pumpAndSettle();
    final sources = tester
        .widgetList<MathText>(find.byType(MathText))
        .map((m) => m.source)
        .join('\n');
    for (final needle in [
      r'\pi r^2',
      r'2\pi r',
      'lw',
      r'\frac{1}{2}bh',
      'c^2 = a^2 + b^2',
      r'x\sqrt{3}',
      r's\sqrt{2}',
      'lwh',
      r'\pi r^2 h',
      r'\frac{4}{3}\pi r^3',
      r'\frac{1}{3}\pi r^2 h',
      r'\frac{1}{3}lwh',
      '360',
      '180',
    ]) {
      expect(sources, contains(needle), reason: needle);
    }
    expect(sources.toLowerCase(), contains('arc length'));
    expect(sources.toLowerCase(), contains('sector'));
  });

  for (final (width, columns) in [(360.0, 1), (900.0, 2)]) {
    testWidgets('MCK-01: formulas take $columns column(s) at $width', (
      tester,
    ) async {
      await _pump(tester, width);
      await tester.tap(find.byType(MockReferenceButton));
      await tester.pumpAndSettle();
      final first = tester.getTopLeft(find.text('Circle')).dx;
      final other = tester.getTopLeft(find.text('Special right triangles')).dx;
      expect(other > first, columns == 2);
      expect(tester.takeException(), isNull);
    });
  }
}
