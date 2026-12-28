import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/shared/widgets/question_view/answer_state.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_shortcuts.dart';
import 'package:sat_east_client/shared/widgets/question_view/practice_feedback.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_data.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view_mode.dart';

const _wide = Size(1280, 800);

const _choices = [
  ChoiceData(label: 'A', md: r'$x = 1$'),
  ChoiceData(label: 'B', md: r'$x = 2$'),
  ChoiceData(label: 'C', md: r'$x = 3$'),
  ChoiceData(label: 'D', md: r'$x = 4$'),
];

const _mcq = QuestionData(
  id: 'q1',
  label: '4.2 · Ex 7',
  stemMd: r'Solve $2x + 3 = 7$.',
  kind: McqKind(_choices),
);

const _mcq3 = QuestionData(
  id: 'q3',
  label: '4.2 · Ex 8',
  stemMd: r'Solve $x = 1$.',
  kind: McqKind([
    ChoiceData(label: 'A', md: r'$x = 1$'),
    ChoiceData(label: 'B', md: r'$x = 2$'),
    ChoiceData(label: 'C', md: r'$x = 3$'),
  ]),
);

const _spr = QuestionData(
  id: 'q2',
  label: '4.2 · Ex 7',
  stemMd: r'Solve $4x = 3$.',
  kind: SprKind(),
);

class _Calls {
  final selects = <String>[];
  final eliminates = <String>[];
  int marks = 0;
  int prevs = 0;
  int nexts = 0;
}

const _practiceIdle = PracticeMode(
  feedback: Idle(),
  rep: 7,
  repTarget: 10,
);

const _homework = HomeworkMode(
  title: 'Homework 4.2',
  index: 5,
  total: 20,
  saveStatus: SaveStatus.saved,
);

HomeworkMode _homeworkAt(int index) => HomeworkMode(
  title: 'Homework 4.2',
  index: index,
  total: 20,
  saveStatus: SaveStatus.saved,
);

QuizMode _quizAt(
  int index, {
  Duration remaining = const Duration(minutes: 9),
}) => QuizMode(
  title: 'Quiz 4.2',
  index: index,
  total: 20,
  remaining: remaining,
  timeBudget: const Duration(minutes: 20),
  warnAt: const Duration(minutes: 5),
);

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: child),
);

Future<_Calls> _pump(
  WidgetTester t, {
  QuestionViewMode mode = _practiceIdle,
  QuestionData question = _mcq,
  bool withMark = false,
  bool withNav = true,
  AnswerState answer = const AnswerState(),
  VoidCallback? onCheck,
  VoidCallback? onSubmit,
}) async {
  t.view.physicalSize = _wide;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final calls = _Calls();
  await t.pumpWidget(
    _app(
      QuestionView(
        title: 'Linear equations',
        question: question,
        mode: mode,
        answer: answer,
        onCheck: onCheck,
        onSubmit: onSubmit,
        onSprChanged: (_) {},
        onSelect: calls.selects.add,
        onEliminate: calls.eliminates.add,
        onMark: withMark ? () => calls.marks++ : null,
        onPrev: withNav ? () => calls.prevs++ : null,
        onNext: withNav ? () => calls.nexts++ : null,
      ),
    ),
  );
  await t.pump();
  return calls;
}

Future<void> _shiftKey(WidgetTester t, LogicalKeyboardKey key) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await t.sendKeyEvent(key);
  await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
}

void main() {
  testWidgets('F-4: digits 1–4 select choices A–D', (t) async {
    final calls = await _pump(t);
    for (final key in [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ]) {
      await t.sendKeyEvent(key);
    }
    expect(calls.selects, ['A', 'B', 'C', 'D']);
  });

  testWidgets('F-4: holding Enter after Check does not trigger Next', (
    t,
  ) async {
    var checks = 0;
    var nexts = 0;
    final feedback = ValueNotifier<PracticeFeedback>(const Idle());
    addTearDown(feedback.dispose);
    await t.pumpWidget(
      _app(
        ValueListenableBuilder(
          valueListenable: feedback,
          builder: (_, value, _) => QuestionView(
            title: 'Practice',
            question: _mcq,
            mode: PracticeMode(feedback: value, rep: 1, repTarget: 2),
            answer: const AnswerState(selected: 'A'),
            onCheck: () {
              checks++;
              feedback.value = const Correct();
            },
            onNext: () => nexts++,
          ),
        ),
      ),
    );
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
    expect(checks, 1);
    expect(nexts, 0);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(nexts, 1);
  });

  testWidgets('F-4: SPR input submission checks the typed answer', (t) async {
    var checks = 0;
    await _pump(
      t,
      question: _spr,
      answer: const AnswerState(sprText: '3/4'),
      onCheck: () => checks++,
    );
    await t.tap(find.byType(TextField));
    await t.testTextInput.receiveAction(TextInputAction.done);
    expect(checks, 1);
  });

  testWidgets('F-4: physical Enter checks while the SPR field has focus', (
    t,
  ) async {
    var checks = 0;
    await _pump(
      t,
      question: _spr,
      answer: const AnswerState(sprText: '3/4'),
      onCheck: () => checks++,
    );
    await t.tap(find.byType(TextField));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(checks, 1);
  });

  testWidgets('F-4: Enter honours a focused button’s action', (t) async {
    var buttonPresses = 0;
    var primaryPresses = 0;
    await t.pumpWidget(
      _app(
        QuestionShortcuts(
          labels: const [],
          choicesInteractive: false,
          onPrimary: () => primaryPresses++,
          child: TextButton(
            autofocus: true,
            onPressed: () => buttonPresses++,
            child: const Text('Other action'),
          ),
        ),
      ),
    );
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(buttonPresses, 1);
    expect(primaryPresses, 0);
  });

  testWidgets('F-4: hardware Enter advances homework SPR only once', (t) async {
    final calls = await _pump(t, mode: _homework, question: _spr);
    await t.tap(find.byType(TextField));
    await t.pump();

    await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.sendKeyUpEvent(LogicalKeyboardKey.enter);

    expect(calls.nexts, 1);
  });

  testWidgets('F-4: hardware numpad Enter checks practice SPR only once', (
    t,
  ) async {
    var checks = 0;
    await _pump(
      t,
      question: _spr,
      answer: const AnswerState(sprText: '3/4'),
      onCheck: () => checks++,
    );
    await t.tap(find.byType(TextField));
    await t.pump();

    await t.sendKeyDownEvent(LogicalKeyboardKey.numpadEnter);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.sendKeyUpEvent(LogicalKeyboardKey.numpadEnter);

    expect(checks, 1);
  });

  testWidgets('F-4: Tab leaves the question scope and Shift+Tab returns', (
    t,
  ) async {
    final inside = FocusNode();
    final outside = FocusNode();
    addTearDown(inside.dispose);
    addTearDown(outside.dispose);
    await t.pumpWidget(
      _app(
        Column(
          children: [
            QuestionShortcuts(
              labels: const [],
              choicesInteractive: false,
              child: TextButton(
                focusNode: inside,
                autofocus: true,
                onPressed: () {},
                child: const Text('Question action'),
              ),
            ),
            TextButton(
              focusNode: outside,
              onPressed: () {},
              child: const Text('Outside action'),
            ),
          ],
        ),
      ),
    );
    await t.pump();
    expect(inside.hasPrimaryFocus, isTrue);

    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(outside.hasPrimaryFocus, isTrue);

    await _shiftKey(t, LogicalKeyboardKey.tab);
    await t.pump();
    expect(inside.hasPrimaryFocus, isTrue);
  });

  testWidgets('F-4: Enter ignores an open dialog', (t) async {
    var checks = 0;
    await _pump(
      t,
      answer: const AnswerState(selected: 'A'),
      onCheck: () => checks++,
    );
    final context = t.element(find.byType(QuestionView));
    final dialog = showDialog<void>(
      context: context,
      requestFocus: false,
      builder: (_) => const AlertDialog(content: Text('Open dialog')),
    );
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(checks, 0);
    Navigator.of(context).pop();
    await t.pumpAndSettle();
    await dialog;
  });

  testWidgets('F-4: Enter does nothing while Check is busy', (t) async {
    var checks = 0;
    await _pump(
      t,
      mode: const PracticeMode(feedback: Checking(), rep: 1, repTarget: 2),
      answer: const AnswerState(selected: 'A'),
      onCheck: () => checks++,
    );
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(checks, 0);
  });

  testWidgets(
    'F-4: Enter does not open the last quiz question’s submit dialog',
    (t) async {
      final calls = await _pump(
        t,
        mode: const QuizMode(
          title: 'Quiz',
          index: 1,
          total: 2,
          remaining: Duration(minutes: 5),
          timeBudget: Duration(minutes: 10),
          warnAt: Duration(minutes: 1),
        ),
        onSubmit: () {},
      );
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(calls.nexts, 0);
      expect(find.text('Submit quiz?'), findsNothing);
    },
  );

  testWidgets('F-4: Enter leaves the last homework question alone', (t) async {
    final calls = await _pump(t, mode: _homeworkAt(19));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(calls.nexts, 0);
  });

  testWidgets('F-4: held Right advances once and preserves homework focus', (
    t,
  ) async {
    final focused = FocusNode();
    addTearDown(focused.dispose);
    final index = ValueNotifier(18);
    addTearDown(index.dispose);
    var steps = 0;
    await t.pumpWidget(
      _app(
        ValueListenableBuilder(
          valueListenable: index,
          builder: (_, value, _) => QuestionShortcuts(
            labels: const [],
            choicesInteractive: false,
            onNext: _homeworkAt(value).forwardAction(() {
              steps++;
              index.value++;
            }),
            child: Row(
              children: [
                TextButton(
                  autofocus: true,
                  focusNode: focused,
                  onPressed: () {},
                  child: const Text('Question action'),
                ),
                TextButton(
                  onPressed: () {},
                  child: const Text('Back to topic'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump();
    expect(focused.hasPrimaryFocus, isTrue);
    await t.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    await t.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    expect(steps, 1);
    expect(focused.hasPrimaryFocus, isTrue);
  });

  testWidgets(
    'PRC-03: desktop SPR keeps focus while an answer is checked',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      final feedback = ValueNotifier<PracticeFeedback>(const Idle());
      addTearDown(feedback.dispose);
      await t.pumpWidget(
        _app(
          ValueListenableBuilder(
            valueListenable: feedback,
            builder: (_, value, _) => QuestionView(
              title: 'Practice',
              question: _spr,
              mode: PracticeMode(feedback: value, rep: 1, repTarget: 2),
              answer: const AnswerState(sprText: '1'),
              onSprChanged: (_) {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final field = t.widget<TextField>(find.byType(TextField)).focusNode!;
      expect(field.hasFocus, isTrue);
      feedback.value = const Checking();
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(field.hasPrimaryFocus, isTrue);
      expect(t.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
      feedback.value = const FirstMiss(missed: '1');
      await t.pumpAndSettle();
      expect(field.hasFocus, isTrue);
    },
  );

  // The last question has no Next, so nothing takes over from the box.
  for (final (name, mode) in <(String, QuestionViewMode)>[
    ('homework', _homeworkAt(19)),
    ('quiz and mock', _quizAt(19)),
  ]) {
    testWidgets(
      'PRC-03: submitting the last $name typed answer keeps the box typing',
      skip: kIsWeb,
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (t) async {
        t.view.physicalSize = _wide;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final typed = <String>[];
        await t.pumpWidget(
          _app(
            QuestionView(
              title: 'Linear equations',
              question: _spr,
              mode: mode,
              answer: const AnswerState(),
              onSprChanged: typed.add,
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.testTextInput.receiveAction(TextInputAction.done);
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
        expect(typed, ['5']);
      },
    );
  }

  testWidgets(
    'PRC-03: at time-up the typed answer box is still disabled',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      await _pump(
        t,
        mode: _quizAt(19, remaining: Duration.zero),
        question: _spr,
      );
      expect(t.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    },
  );

  testWidgets(
    'PRC-03: the input action moves on and the next typed answer has focus',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      final index = ValueNotifier(0);
      addTearDown(index.dispose);
      await t.pumpWidget(
        _app(
          ValueListenableBuilder(
            valueListenable: index,
            builder: (_, value, _) => QuestionView(
              title: 'Homework',
              question: QuestionData(
                id: 'q$value',
                label: 'Exercise',
                stemMd: 'Solve.',
                kind: const SprKind(),
              ),
              mode: _homeworkAt(value),
              answer: const AnswerState(),
              onSprChanged: (_) {},
              onNext: () => index.value++,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(index.value, 1);
      expect(
        t.widget<TextField>(find.byType(TextField)).focusNode!.hasPrimaryFocus,
        isTrue,
      );
      expect(t.testTextInput.hasAnyClients, isTrue);
    },
  );

  testWidgets(
    'F-4: an off-screen SPR does not pull a long stem out of view',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      await _pump(
        t,
        question: QuestionData(
          id: 'long',
          label: 'Exercise',
          stemMd: List.filled(60, 'Read this line first.').join('\n\n'),
          kind: const SprKind(),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isFalse,
      );
      expect(
        t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels,
        0,
      );
    },
  );

  testWidgets(
    'F-4: desktop shortcut help is present before typing a practice answer',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      await _pump(t, question: _spr, onCheck: () {});
      await t.tap(find.byTooltip('Keyboard shortcuts'));
      await t.pumpAndSettle();
      expect(find.text('Enter: Check, then Next'), findsOneWidget);
    },
  );

  testWidgets(
    'F-4: Android SPR opening leaves the field unfocused',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (t) async {
      await _pump(t, question: _spr);
      expect(
        t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isFalse,
      );
      expect(find.byTooltip('Keyboard shortcuts'), findsNothing);
    },
  );

  testWidgets(
    'F-4: desktop SPR takes focus when it opens',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      await _pump(t, question: _spr);
      expect(
        t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    },
  );

  testWidgets(
    'F-4: touch on desktop suppresses SPR autofocus',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      await t.pumpWidget(_app(const SizedBox.expand()));
      await t.tapAt(const Offset(100, 100));
      await _pump(t, question: _spr);
      expect(
        t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isFalse,
      );
    },
  );

  testWidgets(
    'F-4: desktop help lists available choice shortcuts',
    skip: kIsWeb,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (t) async {
      await _pump(t);
      await t.tap(find.byTooltip('Keyboard shortcuts'));
      await t.pumpAndSettle();
      expect(find.text('A–D or 1–4: Select an answer'), findsOneWidget);
      expect(find.text('M: Mark for review'), findsNothing);
    },
  );

  group('QuestionView shortcuts in practice Idle', () {
    testWidgets('F-4: A selects A without clicking into the view', (t) async {
      final calls = await _pump(t);
      await t.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(calls.selects, ['A']);
    });

    testWidgets('F-4: B selects B', (t) async {
      final calls = await _pump(t);
      await t.sendKeyEvent(LogicalKeyboardKey.keyB);
      expect(calls.selects, ['B']);
    });

    testWidgets('F-4: Shift+C eliminates C and does not select', (t) async {
      final calls = await _pump(t);
      await _shiftKey(t, LogicalKeyboardKey.keyC);
      expect(calls.eliminates, ['C']);
      expect(calls.selects, isEmpty);
    });

    testWidgets('F-4: right arrow does not fire onNext under Idle', (t) async {
      final calls = await _pump(t);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(calls.nexts, 0);
      expect(calls.prevs, 0);
    });

    testWidgets('F-4: right arrow fires onNext under Correct', (t) async {
      final calls = await _pump(
        t,
        mode: const PracticeMode(
          feedback: Correct(),
          rep: 7,
          repTarget: 10,
        ),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(calls.nexts, 1);
    });

    testWidgets('F-4: right arrow fires onNext under Revealed', (t) async {
      final calls = await _pump(
        t,
        mode: const PracticeMode(
          feedback: Revealed(key: McqAnswerKey('B'), firstTry: 'A'),
          rep: 7,
          repTarget: 10,
        ),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(calls.nexts, 1);
    });

    testWidgets('F-4: left arrow fires onPrev', (t) async {
      final calls = await _pump(t);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(calls.prevs, 1);
      expect(calls.nexts, 0);
    });

    testWidgets('F-4: arrows do nothing when onNext and onPrev are null', (
      t,
    ) async {
      final calls = await _pump(t, withNav: false);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(calls.nexts, 0);
      expect(calls.prevs, 0);
      expect(t.takeException(), isNull);
    });
  });

  group('QuestionView shortcuts in homework', () {
    testWidgets('F-4: M fires onMark when it is non-null', (t) async {
      final calls = await _pump(t, mode: _homework, withMark: true);
      await t.sendKeyEvent(LogicalKeyboardKey.keyM);
      expect(calls.marks, 1);
    });

    testWidgets('F-4: M does nothing when onMark is null', (t) async {
      final calls = await _pump(t, mode: _homework);
      await t.sendKeyEvent(LogicalKeyboardKey.keyM);
      expect(calls.marks, 0);
      expect(t.takeException(), isNull);
    });

    testWidgets('F-4: arrows fire onPrev and onNext mid-index', (t) async {
      final calls = await _pump(t, mode: _homework);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(calls.prevs, 1);
      expect(calls.nexts, 1);
    });

    testWidgets('F-4: left arrow does nothing at index 0', (t) async {
      final calls = await _pump(t, mode: _homeworkAt(0));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(calls.prevs, 0);
    });

    testWidgets('F-4: right arrow does nothing at the last index', (t) async {
      final calls = await _pump(t, mode: _homeworkAt(19));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(calls.nexts, 0);
    });

    testWidgets('F-4: A selects in homework', (t) async {
      final calls = await _pump(t, mode: _homework);
      await t.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(calls.selects, ['A']);
    });
  });

  group('QuestionView shortcuts while typing in SPR (Review Focus 1)', () {
    testWidgets('F-4: typing a and pressing left fires no callback', (
      t,
    ) async {
      final calls = await _pump(t, question: _spr, withMark: true);
      await t.tap(find.byType(TextField));
      await t.pump();

      await t.sendKeyEvent(LogicalKeyboardKey.keyA);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);

      expect(calls.selects, isEmpty);
      expect(calls.prevs, 0);
      expect(calls.nexts, 0);
    });

    testWidgets('F-4: right arrow and M inside the SPR field fire nothing', (
      t,
    ) async {
      final calls = await _pump(t, question: _spr, withMark: true);
      await t.tap(find.byType(TextField));
      await t.pump();

      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.keyM);

      expect(calls.nexts, 0);
      expect(calls.marks, 0);
    });
  });

  group('QuestionView shortcuts caret in SPR field (final review I1)', () {
    Future<(_Calls, TextEditingController)> pumpSpr(WidgetTester t) async {
      t.view.physicalSize = _wide;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final calls = _Calls();
      await t.pumpWidget(
        _app(
          QuestionView(
            title: 'Linear equations',
            question: _spr,
            mode: _homework,
            answer: const AnswerState(sprText: '123'),
            onSelect: calls.selects.add,
            onEliminate: calls.eliminates.add,
            onPrev: () => calls.prevs++,
            onNext: () => calls.nexts++,
          ),
        ),
      );
      await t.pump();
      return (calls, t.widget<TextField>(find.byType(TextField)).controller!);
    }

    testWidgets('F-4: left arrow in the SPR field moves the caret only', (
      t,
    ) async {
      final (calls, controller) = await pumpSpr(t);
      await t.tap(find.byType(TextField));
      await t.pump();
      controller.selection = const TextSelection.collapsed(offset: 3);
      await t.pump();

      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump();

      expect(controller.selection.baseOffset, 2);
      expect(calls.prevs, 0);
      expect(calls.nexts, 0);
    });

    testWidgets('F-4: left arrow fires onPrev once focus is out of the field', (
      t,
    ) async {
      final (calls, _) = await pumpSpr(t);

      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);

      expect(calls.prevs, 1);
    });
  });

  group('QuestionView shortcuts when locked (Review Focus 2)', () {
    testWidgets('F-4: A does not select under Checking', (t) async {
      final calls = await _pump(
        t,
        mode: const PracticeMode(
          feedback: Checking(),
          rep: 7,
          repTarget: 10,
        ),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.keyA);
      await _shiftKey(t, LogicalKeyboardKey.keyB);
      expect(calls.selects, isEmpty);
      expect(calls.eliminates, isEmpty);
    });

    testWidgets('F-4: A does not select under Revealed', (t) async {
      final calls = await _pump(
        t,
        mode: const PracticeMode(
          feedback: Revealed(key: McqAnswerKey('B'), firstTry: 'A'),
          rep: 7,
          repTarget: 10,
        ),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.keyA);
      await _shiftKey(t, LogicalKeyboardKey.keyB);
      expect(calls.selects, isEmpty);
      expect(calls.eliminates, isEmpty);
    });

    testWidgets('F-4: D does nothing on a 3-choice question', (t) async {
      final calls = await _pump(t, question: _mcq3);
      await t.sendKeyEvent(LogicalKeyboardKey.keyD);
      await _shiftKey(t, LogicalKeyboardKey.keyD);
      expect(calls.selects, isEmpty);
      expect(calls.eliminates, isEmpty);
      expect(t.takeException(), isNull);
    });
  });

  group('QuestionShortcuts', () {
    testWidgets(
      'F-4: with choicesInteractive false A does nothing but M fires onMark',
      (t) async {
        final selects = <String>[];
        final eliminates = <String>[];
        var marks = 0;
        await t.pumpWidget(
          _app(
            QuestionShortcuts(
              labels: const ['A', 'B', 'C', 'D'],
              choicesInteractive: false,
              onSelect: selects.add,
              onEliminate: eliminates.add,
              onMark: () => marks++,
              child: const SizedBox.expand(),
            ),
          ),
        );
        await t.pump();

        await t.sendKeyEvent(LogicalKeyboardKey.keyA);
        await _shiftKey(t, LogicalKeyboardKey.keyB);
        await t.sendKeyEvent(LogicalKeyboardKey.keyM);

        expect(selects, isEmpty);
        expect(eliminates, isEmpty);
        expect(marks, 1);
      },
    );
  });
}
