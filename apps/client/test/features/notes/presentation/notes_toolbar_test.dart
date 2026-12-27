import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/notes/presentation/widgets/notes_toolbar.dart';

void main() {
  late List<String> calls;

  Future<void> pump(
    WidgetTester tester, {
    NotesPosition? position = (page: 3, count: 12),
    double width = 1280,
  }) {
    calls = [];
    tester.view.physicalSize = Size(width, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: NotesToolbar(
            position: position,
            onGoToPage: (page) => calls.add('page $page'),
            onPageEntered: () => calls.add('entered'),
            onZoomIn: () => calls.add('in'),
            onZoomOut: () => calls.add('out'),
            onFitWidth: () => calls.add('width'),
            onFitPage: () => calls.add('page fit'),
          ),
        ),
      ),
    );
  }

  String fieldText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  IconButton button(WidgetTester tester, IconData icon) =>
      tester.widget<IconButton>(find.widgetWithIcon(IconButton, icon));

  testWidgets('LRN-02: the bar shows the page and the count', (tester) async {
    await pump(tester);

    expect(find.text('Page'), findsOneWidget);
    expect(fieldText(tester), '3');
    expect(find.text('of 12'), findsOneWidget);
  });

  testWidgets('LRN-02: previous, next, zoom and fit call back', (tester) async {
    await pump(tester);

    await tester.tap(find.byTooltip('Previous page'));
    await tester.tap(find.byTooltip('Next page'));
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.tap(find.text('Fit width'));
    await tester.tap(find.text('Fit page'));

    expect(calls, ['page 2', 'page 4', 'out', 'in', 'width', 'page fit']);
  });

  testWidgets('LRN-02: there is no previous page before the first', (
    tester,
  ) async {
    await pump(tester, position: (page: 1, count: 12));

    expect(button(tester, AppIcons.previous).onPressed, isNull);
    expect(button(tester, AppIcons.next).onPressed, isNotNull);
  });

  testWidgets('LRN-02: there is no next page after the last', (tester) async {
    await pump(tester, position: (page: 12, count: 12));

    expect(button(tester, AppIcons.next).onPressed, isNull);
  });

  testWidgets('LRN-02: a typed page number jumps there', (tester) async {
    await pump(tester);

    await tester.enterText(find.byType(TextField), '9');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();

    expect(calls, ['page 9', 'entered']);
  });

  for (final input in ['0', '13', 'abc', '']) {
    testWidgets('LRN-02: "$input" restores the current page', (tester) async {
      await pump(tester);

      await tester.enterText(find.byType(TextField), input);
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pump();

      expect(calls, ['entered']);
      expect(fieldText(tester), '3');
    });
  }

  testWidgets('LRN-02: the bar is disabled while loading', (tester) async {
    await pump(tester, position: null);

    expect(button(tester, AppIcons.zoomIn).onPressed, isNull);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('LRN-02: the bar fits at $width', (tester) async {
      await pump(tester, width: width);

      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byTooltip('Zoom in'), findsOneWidget);
    });
  }
}
