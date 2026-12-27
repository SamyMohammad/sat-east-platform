import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_exam_screen.dart';
import 'package:sat_east_client/shared/widgets/choice_tile.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/exam_clock.dart';
import 'package:sat_east_client/shared/widgets/spr_input.dart';

import 'mock_exam_fixture.dart';

final Finder _panel = find.byKey(const ValueKey('mock-reference-panel'));

Future<FakeMockExamCubit> _pump(
  WidgetTester tester, {
  MockExamState? state,
  Stream<MockExamState>? stream,
  double width = 1280,
}) async {
  final cubit = fakeExamCubit(state ?? fixtureModule(), stream: stream);
  await pumpExamWidget(tester, cubit, const MockExamView(), width: width);
  await tester.pumpAndSettle();
  return cubit;
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text(MockCopy.reference));
  await tester.pumpAndSettle();
}

bool _buttonFocused(WidgetTester tester) => Focus.of(
  tester.element(find.text(MockCopy.reference)),
).hasPrimaryFocus;

void main() {
  testWidgets('MCK-01: a wide window opens the sheet beside the question', (
    tester,
  ) async {
    await _pump(tester);
    await _open(tester);
    expect(_panel, findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    final clock = find.text(formatClock(const Duration(minutes: 10)));
    expect(clock.hitTestable(), findsOneWidget);
    expect(
      tester.getRect(clock).overlaps(tester.getRect(_panel)),
      isFalse,
    );
    expect(
      tester.getRect(find.byType(ChoiceTile).first).right,
      lessThanOrEqualTo(tester.getRect(_panel).left),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('MCK-01: answering and arrows work with the panel open', (
    tester,
  ) async {
    final cubit = await _pump(tester);
    await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    verify(() => cubit.select('A')).called(1);
    verify(cubit.next).called(1);
  });

  testWidgets('MCK-01: the clock keeps running with the panel open', (
    tester,
  ) async {
    final states = StreamController<MockExamState>.broadcast();
    addTearDown(states.close);
    await _pump(tester, stream: states.stream);
    await _open(tester);
    const left = Duration(seconds: 599);
    states.add(fixtureModule(remaining: left));
    await tester.pumpAndSettle();
    expect(find.text(formatClock(left)), findsOneWidget);
    expect(_panel, findsOneWidget);
  });

  testWidgets('MCK-01: Esc closes the panel and focuses its button', (
    tester,
  ) async {
    await _pump(tester);
    await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_panel, findsNothing);
    expect(_buttonFocused(tester), isTrue);
  });

  testWidgets('MCK-01: shortcuts and Esc work with focus in the panel', (
    tester,
  ) async {
    final cubit = await _pump(tester);
    await _open(tester);
    Focus.of(tester.element(find.text(MockCopy.close))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    verify(() => cubit.select('B')).called(1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_panel, findsNothing);
    expect(_buttonFocused(tester), isTrue);
  });

  testWidgets('MCK-01: Close closes the panel and focuses its button', (
    tester,
  ) async {
    await _pump(tester);
    await _open(tester);
    await tester.tap(find.text(MockCopy.close));
    await tester.pumpAndSettle();
    expect(_panel, findsNothing);
    expect(_buttonFocused(tester), isTrue);
  });

  testWidgets('MCK-01: opening the panel keeps the typed answer field', (
    tester,
  ) async {
    await _pump(tester, state: fixtureModule(index: 1));
    final before = tester.state<State<SprInput>>(find.byType(SprInput));
    await _open(tester);
    expect(tester.state<State<SprInput>>(find.byType(SprInput)), same(before));
    await tester.tap(find.text(MockCopy.close));
    await tester.pumpAndSettle();
    expect(tester.state<State<SprInput>>(find.byType(SprInput)), same(before));
  });

  testWidgets('MCK-01: the review page opens the panel and Esc closes it', (
    tester,
  ) async {
    await _pump(tester, state: fixtureModule(reviewOpen: true));
    await _open(tester);
    expect(_panel, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_panel, findsNothing);
  });

  testWidgets('MCK-01: Esc still closes it after opening the review page', (
    tester,
  ) async {
    final states = StreamController<MockExamState>.broadcast();
    addTearDown(states.close);
    await _pump(tester, stream: states.stream);
    await _open(tester);
    states.add(fixtureModule(reviewOpen: true));
    await tester.pumpAndSettle();
    expect(_panel, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_panel, findsNothing);
  });

  testWidgets('MCK-01: a narrow window keeps the dialog', (tester) async {
    await _pump(tester, width: 900);
    await _open(tester);
    expect(find.byType(Dialog), findsOneWidget);
    expect(_panel, findsNothing);
  });

  testWidgets('MCK-01: shrinking the window drops the panel', (tester) async {
    await _pump(tester);
    await _open(tester);
    tester.view.physicalSize = const Size(900, 800);
    await tester.pumpAndSettle();
    expect(_panel, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
