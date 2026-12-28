import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/practice/domain/entities/practice.dart';
import 'package:sat_east_client/features/practice/domain/repositories/practice_repository.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_cubit.dart';
import 'package:sat_east_client/features/practice/presentation/screens/practice_screen.dart';
import 'package:sat_east_client/features/practice/presentation/widgets/practice_summary.dart';

class _MockRepository extends Mock implements PracticeRepository {}

const _set = PracticeSet(
  attemptId: 'a1',
  repTarget: 1,
  questions: [
    PracticeQuestion(
      id: 'q1',
      kind: PracticeKind.spr,
      difficulty: 'M',
      stemMd: 'Solve this equation.',
      choices: [],
    ),
  ],
);

/// Opens practice on a typed-answer question and types 58 in the box.
Future<Completer<Result<CheckResult>>> pumpPractice(
  WidgetTester t,
  Size size, {
  bool fromAnotherControl = false,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repository = _MockRepository();
  final reply = Completer<Result<CheckResult>>();
  when(
    () => repository.start('topic-1'),
  ).thenAnswer((_) async => const Success(_set));
  when(
    () => repository.check(
      attemptId: any(named: 'attemptId'),
      questionId: any(named: 'questionId'),
      answer: any(named: 'answer'),
      timeMs: any(named: 'timeMs'),
    ),
  ).thenAnswer((_) => reply.future);
  final cubit = PracticeCubit(repository, () => DateTime(2026));
  addTearDown(cubit.close);
  unawaited(cubit.start('topic-1'));
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: BlocProvider<PracticeCubit>.value(
          value: cubit,
          child: const PracticeView(topicId: 'topic-1'),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  if (fromAnotherControl) {
    // A keyboard student has been on another control before the box.
    Focus.of(t.element(find.text('Report a problem'))).requestFocus();
    await t.pump();
  }
  await t.tap(find.byType(TextField), kind: PointerDeviceKind.mouse);
  await t.pump();
  t.testTextInput.updateEditingValue(
    const TextEditingValue(
      text: '58',
      selection: TextSelection.collapsed(offset: 2),
    ),
  );
  await t.pump();

  return reply;
}

void main() {
  Future<void> enter(WidgetTester t) =>
      t.sendKeyEvent(LogicalKeyboardKey.enter);
  Future<void> done(WidgetTester t) =>
      t.testTextInput.receiveAction(TextInputAction.done);
  // A zero wait is a reply that lands before the box rebuilds as disabled.
  for (final (name, submit, wait) in [
    ('hardware Enter', enter, const Duration(milliseconds: 500)),
    ('the input action', done, const Duration(milliseconds: 500)),
    ('the input action, answered at once', done, Duration.zero),
  ]) {
    testWidgets(
      'PRC-03: the answer box takes typing after a miss sent by $name',
      skip: kIsWeb,
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (t) async {
        final reply = await pumpPractice(
          t,
          const Size(1280, 800),
          fromAnotherControl: true,
        );
        await submit(t);
        if (wait > Duration.zero) await t.pump(wait);
        reply.complete(const Success(CheckMiss()));
        await t.pumpAndSettle();

        final field = t.widget<TextField>(find.byType(TextField));
        expect(field.enabled, isTrue);
        expect(field.focusNode!.hasPrimaryFocus, isTrue);
        expect(t.testTextInput.hasAnyClients, isTrue);
        t.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '5',
            selection: TextSelection.collapsed(offset: 1),
          ),
        );
        await t.pump();
        expect(field.controller!.text, '5');
      },
    );
  }

  // Windows sends the key to the framework and, when nothing handles it, the
  // "done" action to the box. A repeated answer is never checked again.
  for (final (name, again) in [
    (
      'Enter',
      (WidgetTester t) async {
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.testTextInput.receiveAction(TextInputAction.done);
      },
    ),
    (
      'the input action',
      (WidgetTester t) => t.testTextInput.receiveAction(TextInputAction.done),
    ),
  ]) {
    testWidgets(
      'PRC-03: the box takes typing after $name repeats a missed answer',
      skip: kIsWeb,
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (t) async {
        final reply = await pumpPractice(t, const Size(1280, 800));
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pump(const Duration(milliseconds: 500));
        reply.complete(const Success(CheckMiss()));
        await t.pumpAndSettle();

        await again(t);
        await t.pumpAndSettle();

        final field = t.widget<TextField>(find.byType(TextField));
        expect(field.focusNode!.hasPrimaryFocus, isTrue);
        expect(t.testTextInput.hasAnyClients, isTrue);
        t.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '5',
            selection: TextSelection.collapsed(offset: 1),
          ),
        );
        await t.pump();
        expect(field.controller!.text, '5');
      },
    );
  }

  testWidgets(
    'PRC-03: Enter still moves on after a right typed answer',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      final reply = await pumpPractice(t, const Size(1280, 800));
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump(const Duration(milliseconds: 100));
      reply.complete(
        const Success<CheckResult>(
          CheckCorrect(tryNo: 1, key: TextReveal('58'), explanationMd: null),
        ),
      );
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.byType(PracticeSummaryView), findsOneWidget);
    },
  );
}
