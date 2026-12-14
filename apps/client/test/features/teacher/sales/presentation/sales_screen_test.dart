import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/screens/sales_screen.dart';

Future<GoRouter> _pump(
  WidgetTester tester, {
  required String location,
  bool assistant = false,
}) async {
  final router = GoRouter(
    initialLocation: location,
    routes: [
      for (final path in [
        '/teacher/sales/requests',
        '/teacher/sales/requests/o1',
        '/teacher/sales/coupons',
        '/teacher/sales/codes',
        '/teacher/sales/codes/b1',
        '/teacher/sales/prices',
        '/teacher/sales/assistants',
      ])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(
            body: SalesScreen(assistant: assistant, child: Text('Body $path')),
          ),
        ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
  });
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
  await tester.pumpAndSettle();
  return router;
}

int _selected(WidgetTester tester) =>
    tester.widget<TabBar>(find.byType(TabBar)).controller!.index;

void main() {
  test('PAY-03: salesTabIndex maps paths to tabs', () {
    expect(salesTabIndex('/teacher/sales/requests'), 0);
    expect(salesTabIndex('/teacher/sales/requests/o1'), 0);
    expect(salesTabIndex('/teacher/sales/coupons'), 1);
    expect(salesTabIndex('/teacher/sales/codes'), 2);
    expect(salesTabIndex('/teacher/sales/codes/b1'), 2);
    expect(salesTabIndex('/teacher/sales/prices'), 3);
    expect(salesTabIndex('/teacher/sales/assistants'), 4);
    expect(salesTabIndex('/teacher/sales/other'), 0);
  });

  for (final entry in {
    '/teacher/sales/requests': 0,
    '/teacher/sales/requests/o1': 0,
    '/teacher/sales/coupons': 1,
    '/teacher/sales/codes': 2,
    '/teacher/sales/codes/b1': 2,
    '/teacher/sales/prices': 3,
    '/teacher/sales/assistants': 4,
  }.entries) {
    testWidgets('PAY-03: ${entry.key} selects tab ${entry.value}', (
      tester,
    ) async {
      await _pump(tester, location: entry.key);
      expect(_selected(tester), entry.value);
      expect(find.text('Requests'), findsOneWidget);
      expect(find.text('Coupons'), findsOneWidget);
      expect(find.text('Codes'), findsOneWidget);
      expect(find.text('Prices'), findsOneWidget);
      expect(find.text('Assistants'), findsOneWidget);
      expect(find.text('Body ${entry.key}'), findsOneWidget);
    });
  }

  testWidgets('PAY-03: tapping a tab navigates to its route', (tester) async {
    final router = await _pump(tester, location: '/teacher/sales/requests');
    for (final (label, path, index) in [
      ('Coupons', '/teacher/sales/coupons', 1),
      ('Codes', '/teacher/sales/codes', 2),
      ('Prices', '/teacher/sales/prices', 3),
      ('Assistants', '/teacher/sales/assistants', 4),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, path);
      expect(_selected(tester), index);
    }
  });

  testWidgets('ADM-08: an assistant gets no tab bar', (tester) async {
    await _pump(tester, location: '/teacher/sales/requests', assistant: true);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Sales'), findsOneWidget);
    expect(find.text('Body /teacher/sales/requests'), findsOneWidget);
  });
}
