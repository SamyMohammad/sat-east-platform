import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/widgets/player_keys.dart';
import 'package:sat_east_client/features/video/presentation/widgets/video_controls.dart';

class _Calls {
  int toggles = 0;
  int fullscreens = 0;
  int mutes = 0;
  int pointerDone = 0;
  final rates = <double>[];
  final seeks = <double>[];
  final volumes = <double>[];
  final steps = <double>[];
  final menus = <bool>[];
}

void main() {
  Future<_Calls> pump(
    WidgetTester tester, {
    double width = 1280,
    bool muted = false,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = _Calls();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PlayerKeys(
            focusNode: focus,
            onTogglePlay: () => calls.toggles++,
            onSeekBy: calls.steps.add,
            onToggleFullscreen: () => calls.fullscreens++,
            onToggleMute: () => calls.mutes++,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: VideoControls(
                status: EngineStatus.paused,
                positionS: 12,
                durationS: 600,
                rate: 1,
                volume: 1,
                muted: muted,
                fullscreen: false,
                onTogglePlay: () => calls.toggles++,
                onSeek: calls.seeks.add,
                onSetRate: calls.rates.add,
                onSetVolume: calls.volumes.add,
                onToggleMute: () => calls.mutes++,
                onToggleFullscreen: () => calls.fullscreens++,
                onPointerDone: () => calls.pointerDone++,
                onMenuChanged: calls.menus.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return calls;
  }

  /// Moves keyboard focus to the control with [tooltip] (or the slider).
  Future<void> focusOn(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus!.context!;
      var inside = false;
      final targets = tester.elementList(finder).toSet();
      focused.visitAncestorElements((element) {
        inside = targets.contains(element);
        return !inside;
      });
      if (inside) return;
    }
    fail('Tab never reached $finder');
  }

  for (final width in [360.0, 1280.0]) {
    testWidgets('LRN-02: controls fit $width with every speed', (tester) async {
      final calls = await pump(tester, width: width);
      expect(find.text('0:12 / 10:00'), findsOneWidget);
      await tester.tap(find.text('1\u00d7'));
      await tester.pumpAndSettle();
      for (final label in ['0.75', '1.25', '1.5', '1.75', '2']) {
        expect(find.text('$label\u00d7'), findsOneWidget);
      }
      await tester.tap(find.text('2\u00d7'));
      await tester.pumpAndSettle();
      expect(calls.rates, [2]);
      expect(calls.menus, [true, false]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('LRN-02: Space, arrows, F and M from the player', (tester) async {
    final calls = await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(calls.toggles, 1);
    expect(calls.steps, [10, -10]);
    expect(calls.fullscreens, 1);
    expect(calls.mutes, 1);
  });

  testWidgets('LRN-02: a held Space toggles once', (tester) async {
    final calls = await pump(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(calls.toggles, 1);
  });

  testWidgets('LRN-02: Space presses a focused button', (tester) async {
    final calls = await pump(tester);
    await focusOn(tester, find.byTooltip('Full screen'));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(calls.fullscreens, 1);
    expect(calls.toggles, 0);
  });

  testWidgets('LRN-02: Space opens the focused speed menu', (tester) async {
    final calls = await pump(tester);
    await focusOn(tester, find.byType(PopupMenuButton<double>));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('1.75\u00d7'), findsOneWidget);
    expect(calls.toggles, 0);
  });

  testWidgets('LRN-02: the focused seek bar steps 10 seconds', (tester) async {
    final calls = await pump(tester);
    await focusOn(tester, find.byType(Slider).first);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(calls.seeks, [22, 2]);
    expect(calls.steps, isEmpty);
    expect(calls.toggles, 1);
  });

  testWidgets('LRN-02: arrows stay on the focused volume slider', (
    tester,
  ) async {
    final calls = await pump(tester);
    await focusOn(tester, find.byType(Slider).last);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(calls.volumes, hasLength(2));
    expect(calls.steps, isEmpty);
    expect(calls.pointerDone, 0);
  });

  testWidgets('LRN-02: dragging shows the time and seeks once', (tester) async {
    final calls = await pump(tester);
    final bar = tester.getRect(find.byType(Slider).first);
    final gesture = await tester.startGesture(
      Offset(bar.left + 40, bar.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(bar.center);
    await tester.pump();
    await gesture.moveBy(const Offset(10, 0));
    await tester.pump();
    final label = tester.widget<Text>(find.byKey(const ValueKey('seek-time')));
    expect(label.data, startsWith('5:'));
    expect(calls.seeks, isEmpty);

    await gesture.up();
    await tester.pump();

    expect(calls.seeks, hasLength(1));
    expect(calls.seeks.single, closeTo(305, 10));
    expect(find.byKey(const ValueKey('seek-time')), findsNothing);
    expect(calls.pointerDone, 1);
  });

  testWidgets('LRN-02: mute button and volume slider', (tester) async {
    final calls = await pump(tester);
    await tester.tap(find.byTooltip('Mute'));
    await tester.tap(find.byType(Slider).last);
    await tester.pump();
    expect(calls.mutes, 1);
    expect(calls.volumes.single, closeTo(0.5, 0.05));
  });

  testWidgets('LRN-02: muted shows Unmute and an empty slider', (tester) async {
    await pump(tester, muted: true);
    expect(find.byTooltip('Unmute'), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider).last).value, 0);
  });

  testWidgets('LRN-02: Alt+Left on the seek bar is left to the app', (
    tester,
  ) async {
    final calls = await pump(tester);
    await focusOn(tester, find.byType(Slider).first);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    final handled = await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(handled, isFalse);
    expect(calls.seeks, isEmpty);
  });

  testWidgets('LRN-02: a right click does not hand focus away later', (
    tester,
  ) async {
    final calls = await pump(tester);
    await tester.tap(find.byType(Slider).last, buttons: kSecondaryButton);
    await tester.pump();
    await focusOn(tester, find.byType(Slider).last);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();

    expect(calls.pointerDone, 0);
  });
}
