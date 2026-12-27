import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/shared/widgets/protected_content.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_shortcuts.dart';
import 'package:sat_east_client/shared/widgets/tiled_watermark.dart';

class _MockSecureScreenCubit extends MockCubit<SecureScreenState>
    implements SecureScreenCubit {}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => taps++),
    child: Text('taps $taps'),
  );
}

const _hidden = 'Content hidden';

/// Read from the tree itself: a finder can return a node already dropped.
List<String> semanticsLabels(WidgetTester tester) {
  final labels = <String>[];
  void walk(SemanticsNode node) {
    labels.add(node.label);
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  walk(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return labels;
}

void main() {
  late _MockSecureScreenCubit cubit;
  late StreamController<SecureScreenState> states;

  setUp(() {
    cubit = _MockSecureScreenCubit();
    states = StreamController<SecureScreenState>.broadcast(sync: true);
    whenListen(
      cubit,
      states.stream,
      initialState: const SecureScreenState(),
    );
  });

  tearDown(() => states.close());

  Future<void> pump(
    WidgetTester tester, {
    bool scoped = true,
    bool watermark = false,
  }) {
    final content = ProtectedContent(
      watermark: watermark,
      child: const _Counter(),
    );
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: scoped
              ? SecureScreenScope(cubit: cubit, child: content)
              : content,
        ),
      ),
    );
  }

  void emit(WidgetTester tester, SecureScreenState state) {
    when(() => cubit.state).thenReturn(state);
    states.add(state);
  }

  testWidgets('SEC-05: without a scope the child renders unprotected', (
    tester,
  ) async {
    await pump(tester, scoped: false);

    expect(find.text('taps 0'), findsOneWidget);
    expect(find.text(_hidden), findsNothing);
  });

  testWidgets('SEC-05: disabled protection shows only the child', (
    tester,
  ) async {
    await pump(tester, watermark: true);

    expect(find.text('taps 0'), findsOneWidget);
    expect(find.byType(TiledWatermark), findsNothing);
    expect(find.text(_hidden), findsNothing);
  });

  testWidgets('SEC-05: enabled but not obscured shows the child', (
    tester,
  ) async {
    await pump(tester);
    emit(tester, const SecureScreenState(enabled: true));
    await tester.pump();

    expect(find.text('taps 0'), findsOneWidget);
    expect(find.text(_hidden), findsNothing);
  });

  testWidgets('SEC-05: obscured shows the overlay message', (tester) async {
    await pump(tester);
    emit(tester, const SecureScreenState(enabled: true, obscured: true));
    await tester.pump();

    expect(find.text(_hidden), findsOneWidget);
  });

  testWidgets('SEC-05: the overlay absorbs taps on the content', (
    tester,
  ) async {
    await pump(tester);
    emit(tester, const SecureScreenState(enabled: true, obscured: true));
    await tester.pump();

    await tester.tap(find.text('taps 0'), warnIfMissed: false);

    expect(find.text('taps 1'), findsNothing);
  });

  testWidgets('SEC-05: revealing restores the overlay-free child', (
    tester,
  ) async {
    await pump(tester);
    emit(tester, const SecureScreenState(enabled: true, obscured: true));
    await tester.pump();
    emit(tester, const SecureScreenState(enabled: true));
    await tester.pump();

    expect(find.text(_hidden), findsNothing);
  });

  testWidgets('SEC-05: toggling protection keeps the child state', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('taps 0'));
    await tester.pump();

    emit(tester, const SecureScreenState(enabled: true, obscured: true));
    await tester.pump();
    emit(tester, const SecureScreenState(enabled: true));
    await tester.pump();

    expect(find.text('taps 1'), findsOneWidget);
  });

  testWidgets('SEC-05: the watermark shows for an enabled student', (
    tester,
  ) async {
    await pump(tester, watermark: true);
    emit(
      tester,
      const SecureScreenState(enabled: true, watermark: 'Sara Ali · ABCDEF'),
    );
    await tester.pump();

    expect(find.byType(TiledWatermark), findsOneWidget);
  });

  testWidgets('SEC-05: no watermark unless the caller asks for one', (
    tester,
  ) async {
    await pump(tester);
    emit(
      tester,
      const SecureScreenState(enabled: true, watermark: 'Sara Ali · ABCDEF'),
    );
    await tester.pump();

    expect(find.byType(TiledWatermark), findsNothing);
  });

  testWidgets('SEC-05: the watermark never blocks taps', (tester) async {
    await pump(tester, watermark: true);
    emit(
      tester,
      const SecureScreenState(enabled: true, watermark: 'Sara Ali · ABCDEF'),
    );
    await tester.pump();

    await tester.tap(find.text('taps 0'));
    await tester.pump();

    expect(find.text('taps 1'), findsOneWidget);
  });

  testWidgets('SEC-05: a focused child is out of focus while obscured', (
    tester,
  ) async {
    await pump(tester);
    final node = Focus.of(tester.element(find.text('taps 0')))..requestFocus();
    await tester.pump();
    expect(node.hasPrimaryFocus, isTrue);

    emit(tester, const SecureScreenState(enabled: true, obscured: true));
    await tester.pump();
    expect(node.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('taps 0'), findsOneWidget);

    emit(tester, const SecureScreenState(enabled: true));
    await tester.pump();
    await tester.pump();
    expect(node.hasPrimaryFocus, isTrue);
  });

  testWidgets('SEC-05: the field that had focus gets it back', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SecureScreenScope(
            cubit: cubit,
            child: const ProtectedContent(
              child: QuestionShortcuts(
                labels: [],
                choicesInteractive: true,
                child: TextField(),
              ),
            ),
          ),
        ),
      ),
    );
    final field = tester
        .widget<EditableText>(find.byType(EditableText))
        .focusNode;
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(field.hasPrimaryFocus, isTrue);

    emit(tester, const SecureScreenState(enabled: true, obscured: true));
    await tester.pump();
    expect(field.hasFocus, isFalse);

    emit(tester, const SecureScreenState(enabled: true));
    await tester.pump();
    await tester.pump();
    expect(field.hasPrimaryFocus, isTrue);
  });

  for (final (name, state) in const [
    ('obscured', SecureScreenState(enabled: true, obscured: true)),
    (
      'unconfirmed',
      SecureScreenState(enabled: true, protection: ProtectionStatus.pending),
    ),
  ]) {
    testWidgets('SEC-05: controls are dead while $name', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SecureScreenScope(
              cubit: cubit,
              child: const ProtectedControls(child: _Counter()),
            ),
          ),
        ),
      );
      final node = Focus.of(tester.element(find.text('taps 0')));
      expect(semanticsLabels(tester), contains('taps 0'));

      emit(tester, state);
      await tester.pump();

      await tester.tap(find.text('taps 0'), warnIfMissed: false);
      node.requestFocus();
      await tester.pump();
      expect(node.hasFocus, isFalse);
      expect(find.text('taps 0'), findsOneWidget);
      expect(semanticsLabels(tester), isNot(contains('taps 0')));
      semantics.dispose();
    });
  }

  group('SEC-13: fail closed', () {
    const pending = SecureScreenState(
      enabled: true,
      protection: ProtectionStatus.pending,
    );
    const failed = SecureScreenState(
      enabled: true,
      protection: ProtectionStatus.failed,
    );
    const confirmed = SecureScreenState(
      enabled: true,
      protection: ProtectionStatus.confirmed,
    );
    const failedTitle = 'Screen protection is off';

    Finder child() => find.text('taps 0', skipOffstage: false);

    Future<void> pumpIn(
      WidgetTester tester,
      SecureScreenState initial, {
      Size size = const Size(800, 600),
      Widget? content,
      bool watermark = false,
      bool examClockRunning = false,
      double textScale = 1,
    }) {
      whenListen(cubit, states.stream, initialState: initial);
      when(() => cubit.state).thenReturn(initial);
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          // The test font is about twice as wide as the app font, so size
          // checks scale it down to real text widths.
          builder: (context, app) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: app!,
          ),
          home: Scaffold(
            body: SecureScreenScope(
              cubit: cubit,
              child: Center(
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: ProtectedContent(
                    watermark: watermark,
                    examClockRunning: examClockRunning,
                    child: content ?? const _Counter(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('pending never paints the child and shows a loader', (
      tester,
    ) async {
      final painter = _CountingPainter();
      await pumpIn(
        tester,
        pending,
        content: CustomPaint(painter: painter, size: const Size(100, 100)),
      );

      expect(painter.paints, 0);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.bySemanticsLabel('Securing this screen'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);

      emit(tester, confirmed);
      await tester.pump();

      expect(painter.paints, greaterThan(0));
    });

    testWidgets('failed never paints the child either', (tester) async {
      final painter = _CountingPainter();
      await pumpIn(
        tester,
        failed,
        content: CustomPaint(painter: painter, size: const Size(100, 100)),
      );

      expect(painter.paints, 0);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('pending keeps the child out of semantics and pointer', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpIn(tester, confirmed);
      expect(semanticsLabels(tester), contains('taps 0'));

      emit(tester, pending);
      await tester.pump();

      expect(semanticsLabels(tester), isNot(contains('taps 0')));
      await tester.tap(child(), warnIfMissed: false);
      expect(find.text('taps 1', skipOffstage: false), findsNothing);
      semantics.dispose();
    });

    testWidgets('keys do not reach the child while blocked, and work after', (
      tester,
    ) async {
      final pressed = <String>[];
      await pumpIn(
        tester,
        pending,
        content: QuestionShortcuts(
          labels: const ['A', 'B', 'C', 'D'],
          choicesInteractive: true,
          onSelect: pressed.add,
          child: const SizedBox.expand(),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(pressed, isEmpty);

      emit(tester, confirmed);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);

      expect(pressed, ['B']);
    });

    testWidgets('failed shows the cover with a Try again button', (
      tester,
    ) async {
      await pumpIn(tester, confirmed);
      emit(tester, failed);
      await tester.pump();

      expect(find.text(failedTitle), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('failed is announced as a live region', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpIn(tester, confirmed);
      emit(tester, failed);
      await tester.pump();

      expect(
        tester.getSemantics(find.text(failedTitle)),
        matchesSemantics(
          label: '$failedTitle\n${ProtectedContent.unprotectedBody}',
          isLiveRegion: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('Try again calls the cubit', (tester) async {
      await pumpIn(tester, failed);

      await tester.tap(find.text('Try again'));

      verify(() => cubit.retry()).called(1);
    });

    testWidgets('blocking keeps the child state and confirming reveals it', (
      tester,
    ) async {
      await pumpIn(tester, confirmed);
      await tester.tap(find.text('taps 0'));
      await tester.pump();

      emit(tester, pending);
      await tester.pump();
      emit(tester, failed);
      await tester.pump();
      emit(tester, confirmed);
      await tester.pump();

      expect(find.text('taps 1'), findsOneWidget);
      expect(find.text(failedTitle), findsNothing);
    });

    testWidgets('confirmed shows the child like any enabled student', (
      tester,
    ) async {
      await pumpIn(tester, confirmed);

      expect(find.text('taps 0'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('the watermark is not painted over a blocked cover', (
      tester,
    ) async {
      await pumpIn(
        tester,
        const SecureScreenState(
          enabled: true,
          protection: ProtectionStatus.failed,
          watermark: 'Sara Ali · ABCDEF',
        ),
        watermark: true,
      );

      expect(find.byType(TiledWatermark), findsNothing);
    });

    for (final size in const [
      Size(360, 202),
      Size(360, 640),
      Size(1280, 800),
    ]) {
      testWidgets(
        'the cover keeps a normal button inside ${size.width.toInt()}x'
        '${size.height.toInt()}',
        (tester) async {
          await pumpIn(
            tester,
            failed,
            size: size,
            content: const SizedBox.expand(),
            textScale: 0.5,
          );

          expect(tester.takeException(), isNull);
          final button = tester.getRect(find.byType(FilledButton));
          expect(button.height, inInclusiveRange(48, 56));
          expect(
            Offset.zero & size,
            predicate<Rect>(
              (r) =>
                  r.contains(button.topLeft) && r.contains(button.bottomRight),
            ),
          );

          await tester.tap(find.text('Try again'));
          verify(() => cubit.retry()).called(1);
        },
      );
    }

    const keepsFailing = SecureScreenState(
      enabled: true,
      protection: ProtectionStatus.failed,
      failures: 3,
    );

    testWidgets('one failed retry does not suggest a fix yet', (tester) async {
      await pumpIn(
        tester,
        const SecureScreenState(
          enabled: true,
          protection: ProtectionStatus.failed,
          failures: 2,
        ),
      );

      expect(find.text(ProtectedContent.recoveryHint), findsNothing);
    });

    testWidgets('the second failed retry says what to try', (tester) async {
      await pumpIn(tester, keepsFailing);

      expect(find.text(ProtectedContent.recoveryHint), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('a timed exam says the clock is still running', (tester) async {
      await pumpIn(tester, failed, examClockRunning: true);

      expect(find.text('Your exam clock is still running.'), findsOneWidget);
    });

    testWidgets('untimed content says nothing about a clock', (tester) async {
      await pumpIn(tester, failed);

      expect(find.text('Your exam clock is still running.'), findsNothing);
    });

    for (final size in const [Size(360, 202), Size(1280, 800)]) {
      testWidgets(
        'the longest cover does not overflow at ${size.width.toInt()}x'
        '${size.height.toInt()}',
        (tester) async {
          await pumpIn(
            tester,
            keepsFailing,
            size: size,
            content: const SizedBox.expand(),
            examClockRunning: true,
            textScale: 0.5,
          );

          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('Try again'));
          await tester.tap(find.text('Try again'));
          verify(() => cubit.retry()).called(1);
        },
      );
    }

    testWidgets('a quiet loader fits a short container', (tester) async {
      await pumpIn(
        tester,
        pending,
        size: const Size(360, 202),
        content: const SizedBox.expand(),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });
}

class _CountingPainter extends CustomPainter {
  int paints = 0;

  @override
  void paint(Canvas canvas, Size size) => paints++;

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
