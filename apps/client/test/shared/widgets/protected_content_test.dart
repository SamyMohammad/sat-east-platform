import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/shared/widgets/protected_content.dart';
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
}
