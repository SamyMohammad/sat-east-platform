import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/captcha/turnstile_windows.dart';

void main() {
  group('SEC-13: WindowsBoundsSync', () {
    late List<double> heights;
    late ValueNotifier<double> top;

    Future<void> pump(WidgetTester tester) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder<double>(
          valueListenable: top,
          builder: (_, offset, _) => Column(
            children: [
              SizedBox(height: offset),
              SizedBox(
                width: 300,
                height: 65,
                child: WindowsBoundsSync(
                  onVisibleChanged: (_) {},
                  child: LayoutBuilder(
                    builder: (_, constraints) {
                      heights.add(constraints.maxHeight);
                      return const SizedBox.expand();
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    setUp(() {
      heights = [];
      top = ValueNotifier(0);
    });

    testWidgets('SEC-13: a still view is laid out once', (tester) async {
      await pump(tester);
      await tester.pump();
      await tester.pump();

      expect(heights, [65]);
    });

    testWidgets('SEC-13: a view that moves is laid out again, by a hair', (
      tester,
    ) async {
      await pump(tester);
      top.value = 40;
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(heights.length, greaterThan(1));
      expect(heights.last, isNot(65.0));
      expect(heights.last, closeTo(65, 0.01));
    });

    testWidgets('SEC-13: it settles once the view stops moving', (
      tester,
    ) async {
      await pump(tester);
      top.value = 40;
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      final settled = heights.length;
      await tester.pump();
      await tester.pump();

      expect(heights.length, settled);
    });
  });

  group('SEC-13: WindowsBoundsSync visibility', () {
    Widget app({
      required ScrollController scroll,
      required List<bool> seen,
      double viewport = 300,
    }) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            height: viewport,
            child: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 200),
                  SizedBox(
                    width: 300,
                    height: 65,
                    child: WindowsBoundsSync(
                      onVisibleChanged: seen.add,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  const SizedBox(height: 600),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    testWidgets('SEC-13: fully inside the scroll view stays shown', (
      tester,
    ) async {
      final seen = <bool>[];
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(app(scroll: scroll, seen: seen));
      await tester.pump();
      await tester.pump();

      expect(seen, isEmpty);
    });

    testWidgets('SEC-13: scrolled partly out of the scroll view hides it', (
      tester,
    ) async {
      final seen = <bool>[];
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(app(scroll: scroll, seen: seen));
      await tester.pump();

      scroll.jumpTo(220); // the top 20 px of the box are above the viewport
      await tester.pump();
      await tester.pump();
      expect(seen, [false]);

      scroll.jumpTo(0);
      await tester.pump();
      await tester.pump();
      expect(seen, [false, true]);
    });

    testWidgets('SEC-13: below the bottom of the scroll view hides it', (
      tester,
    ) async {
      final seen = <bool>[];
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      // A 220 px viewport ends in the middle of the box.
      await tester.pumpWidget(app(scroll: scroll, seen: seen, viewport: 220));
      await tester.pump();
      await tester.pump();

      expect(seen, [false]);
    });

    testWidgets('SEC-13: a dialog or menu over the page hides it', (
      tester,
    ) async {
      final seen = <bool>[];
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(app(scroll: scroll, seen: seen));
      await tester.pump();
      final context = tester.element(find.byType(Scaffold));

      unawaited(
        showDialog<void>(
          context: context,
          builder: (_) => const AlertDialog(title: Text('Over it')),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(seen, [false]);

      Navigator.of(context).pop();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(seen, [false, true]);
    });
  });
}
