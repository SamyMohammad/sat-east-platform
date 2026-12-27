import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/main.dart' as app_main;
import 'package:sat_east_client/startup.dart';

final class _FakeReporter implements ErrorReporter {
  _FakeReporter({this.completes = true});

  final bool completes;
  final errors = <Object>[];

  @override
  Future<void> captureError(
    Object error,
    StackTrace? stackTrace, {
    String? hint,
  }) {
    errors.add(error);
    return completes ? Future<void>.value() : Completer<void>().future;
  }

  @override
  Future<void> setUser(String userId) async {}

  @override
  Future<void> clearUser() async {}
}

const _title = "The app couldn't start";

void main() {
  Future<Widget> failingStart() async => throw StateError('secret detail');

  testWidgets('a failed start is reported once and shows the error screen', (
    tester,
  ) async {
    final reporter = _FakeReporter();
    final shown = <Widget>[];

    await runStartup(reporter: reporter, start: failingStart, run: shown.add);
    await tester.pumpWidget(shown.single);

    expect(reporter.errors, [isA<StateError>()]);
    expect(find.text(_title), findsOneWidget);
    expect(
      find.text(
        'Close the app and open it again. If this keeps happening, '
        'contact your teacher.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('secret detail'), findsNothing);
  });

  testWidgets('a successful start runs the app and no error screen', (
    tester,
  ) async {
    final reporter = _FakeReporter();
    final shown = <Widget>[];
    const app = SizedBox();

    await runStartup(
      reporter: reporter,
      start: () async => app,
      run: shown.add,
    );

    expect(shown, [same(app)]);
    expect(reporter.errors, isEmpty);
  });

  testWidgets('the screen does not wait for a reporter that hangs', (
    tester,
  ) async {
    final shown = <Widget>[];

    unawaited(
      runStartup(
        reporter: _FakeReporter(completes: false),
        start: failingStart,
        run: shown.add,
      ),
    );
    await tester.pump();

    expect(shown, [isA<StartupErrorApp>()]);
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('the error screen fits at ${width.toInt()} px', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 640);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const StartupErrorApp());

      expect(find.text(_title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  // Tests run without --dart-define, so main() hits the missing-config error.
  testWidgets('main shows the error screen when the config is missing', (
    tester,
  ) async {
    await app_main.main();
    await tester.pump();

    expect(find.text(_title), findsOneWidget);
  });
}
