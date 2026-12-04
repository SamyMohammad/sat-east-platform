import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/presentation/deferred_copy.dart';
import 'package:sat_east_client/core/router/deferred_route.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';

Future<void> _pump(WidgetTester tester, DeferredLoader loader) =>
    tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: DeferredRoute(
          loader: loader,
          builder: (_) => const Text('Loaded page'),
        ),
      ),
    );

void main() {
  testWidgets('P5: shows the loading state until the library loads', (
    tester,
  ) async {
    final completer = Completer<void>();
    await _pump(tester, DeferredLoader(() => completer.future));
    expect(find.text(DeferredCopy.loading), findsOneWidget);
    expect(find.text('Loaded page'), findsNothing);
    completer.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Loaded page'), findsOneWidget);
    expect(find.text(DeferredCopy.loading), findsNothing);
  });

  testWidgets('P5: a failed load shows the error and retry loads again', (
    tester,
  ) async {
    var calls = 0;
    var fail = true;
    final loader = DeferredLoader(() async {
      calls++;
      if (fail) throw StateError('offline');
    });
    await _pump(tester, loader);
    await tester.pump();
    await tester.pump();
    expect(find.text(DeferredCopy.errorTitle), findsOneWidget);
    expect(find.text(DeferredCopy.errorBody), findsOneWidget);
    expect(find.text('Loaded page'), findsNothing);

    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Loaded page'), findsOneWidget);
    expect(find.text(DeferredCopy.errorTitle), findsNothing);
  });

  testWidgets('P5: an already loaded library builds without a loading frame', (
    tester,
  ) async {
    var calls = 0;
    final loader = DeferredLoader(() async => calls++);
    await loader.load();
    await _pump(tester, loader);
    expect(find.text('Loaded page'), findsOneWidget);
    expect(find.text(DeferredCopy.loading), findsNothing);
    expect(calls, 1);
  });

  test('P5: concurrent loads share one call', () async {
    var calls = 0;
    final loader = DeferredLoader(() async => calls++);
    await Future.wait([loader.load(), loader.load()]);
    expect(calls, 1);
    expect(loader.isLoaded, isTrue);
  });
}
