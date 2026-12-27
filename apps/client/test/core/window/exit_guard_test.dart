import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/app.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/window/exit_guard.dart';

import '../router/fake_home_cubit.dart';

class _Reporter extends Mock implements ErrorReporter {}

void main() {
  test('MCK-01: a second close request does not open another prompt', () async {
    final guard = ExitGuard();
    final decision = Completer<bool>();
    var prompts = 0;
    guard.register(() {
      prompts++;
      return decision.future;
    });

    final first = guard.canExit();
    expect(await guard.canExit(), isFalse);
    expect(prompts, 1);
    decision.complete(false);
    expect(await first, isFalse);
    expect(await guard.canExit(), isFalse);
    expect(prompts, 2);
  });

  test(
    'MCK-01: disposal of a previous screen keeps the current guard',
    () async {
      final guard = ExitGuard();
      final unregisterPrevious = guard.register(() async => true);
      guard.register(() async => false);
      unregisterPrevious();

      expect(await guard.canExit(), isFalse);
    },
  );

  test('MCK-01: the window is restored before the question', () async {
    final order = <String>[];
    final guard = ExitGuard(restore: () async => order.add('restore'))
      ..register(() async {
        order.add('ask');
        return false;
      });
    await guard.canExit();
    expect(order, ['restore', 'ask']);
  });

  test('MCK-01: nothing is restored without a registered screen', () async {
    var restores = 0;
    final guard = ExitGuard(restore: () async => restores++);
    expect(await guard.canExit(), isTrue);
    expect(restores, 0);
  });

  test('MCK-01: a failed restore still asks and is reported', () async {
    final errors = <Object>[];
    final guard = ExitGuard(
      restore: () async => throw StateError('no window'),
      onRestoreError: (error, _) => errors.add(error),
    )..register(() async => false);
    expect(await guard.canExit(), isFalse);
    expect(errors, hasLength(1));
  });

  testWidgets(
    'MCK-01: app exit follows the active confirmation',
    (tester) async {
      await registerFakeHomeCubit();
      addTearDown(unregisterFakeHomeCubit);
      final guard = ExitGuard();
      getIt.registerSingleton(guard);
      addTearDown(() => getIt.unregister<ExitGuard>());
      await tester.pumpWidget(const App());

      var confirm = false;
      final unregister = guard.register(() async => confirm);
      expect(
        await tester.binding.handleRequestAppExit(),
        AppExitResponse.cancel,
      );
      confirm = true;
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      unregister();
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'MCK-01: app exit reports a failed confirmation and allows closing',
    (tester) async {
      await registerFakeHomeCubit();
      addTearDown(unregisterFakeHomeCubit);
      final error = StateError('Confirmation failed');
      final guard = ExitGuard()..register(() async => throw error);
      getIt.registerSingleton(guard);
      addTearDown(() => getIt.unregister<ExitGuard>());
      final reporter = _Reporter();
      when(
        () => reporter.captureError(error, any(), hint: 'Confirm app exit'),
      ).thenAnswer((_) async {});
      await tester.pumpWidget(App(reporter: reporter));

      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      verify(
        () => reporter.captureError(error, any(), hint: 'Confirm app exit'),
      ).called(1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
