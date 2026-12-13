import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_pager.dart';

Future<void> _pump(
  WidgetTester tester, {
  VoidCallback? onPrevious,
  VoidCallback? onNext,
  int start = 21,
  int end = 40,
  int total = 55,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: SalesPager(
        start: start,
        end: end,
        total: total,
        onPrevious: onPrevious,
        onNext: onNext,
      ),
    ),
  ),
);

IconButton _button(WidgetTester tester, String tooltip) => tester.widget(
  find.ancestor(
    of: find.byTooltip(tooltip),
    matching: find.byType(IconButton),
  ),
);

void main() {
  testWidgets('PAY-05: shows the range', (tester) async {
    await _pump(tester, onPrevious: () {}, onNext: () {});
    expect(find.text('21\u201340 of 55'), findsOneWidget);
  });

  testWidgets('PAY-05: shows 0 of 0 when there are no rows', (tester) async {
    await _pump(tester, start: 0, end: 0, total: 0);
    expect(find.text('0 of 0'), findsOneWidget);
  });

  testWidgets('PAY-05: a null callback disables its button', (tester) async {
    await _pump(tester, onNext: () {});
    expect(_button(tester, 'Previous page').onPressed, isNull);
    expect(_button(tester, 'Next page').onPressed, isNotNull);
  });

  testWidgets('PAY-05: the buttons call their callbacks', (tester) async {
    var previous = 0;
    var next = 0;
    await _pump(tester, onPrevious: () => previous++, onNext: () => next++);
    await tester.tap(find.byTooltip('Previous page'));
    await tester.tap(find.byTooltip('Next page'));
    expect((previous, next), (1, 1));
  });
}
