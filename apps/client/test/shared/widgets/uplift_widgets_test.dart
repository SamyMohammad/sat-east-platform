import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/shared/widgets/band_surface.dart';
import 'package:sat_east_client/shared/widgets/painters/band_painter.dart';
import 'package:sat_east_client/shared/widgets/painters/rising_curve_painter.dart';
import 'package:sat_east_client/shared/widgets/path_rail.dart';
import 'package:sat_east_client/shared/widgets/rising_curve_progress.dart';
import 'package:sat_east_client/shared/widgets/tint_grid_surface.dart';
import 'package:sat_east_client/shared/widgets/unlock_celebration.dart';

Widget _host(Widget child, {bool reduced = false, bool dark = false}) =>
    MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(body: child),
      ),
    );

RisingCurvePainter _curve(WidgetTester t) {
  final paint = t
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(RisingCurveProgress),
          matching: find.byType(CustomPaint),
        ),
      )
      .firstWhere((p) => p.painter is RisingCurvePainter);
  return paint.painter! as RisingCurvePainter;
}

double _fill(WidgetTester t) => t
    .widget<FractionallySizedBox>(find.byKey(const ValueKey('path-rail-fill')))
    .heightFactor!;

void main() {
  group('BandSurface', () {
    for (final dark in [false, true]) {
      testWidgets('uplift: band paints band tokens and default ink ($dark)', (
        t,
      ) async {
        final colors = dark ? AppColors.dark : AppColors.light;
        await t.pumpWidget(
          _host(const BandSurface(child: Text('Hello')), dark: dark),
        );
        final box = t.widget<ColoredBox>(
          find.descendant(
            of: find.byType(BandSurface),
            matching: find.byType(ColoredBox),
          ),
        );
        expect(box.color, colors.band);
        final painter = t
            .widgetList<CustomPaint>(
              find.descendant(
                of: find.byType(BandSurface),
                matching: find.byType(CustomPaint),
              ),
            )
            .map((p) => p.painter)
            .whereType<BandPainter>()
            .single;
        expect(painter.grid, colors.bandGrid);
        expect(painter.glow, colors.bandGlow);
        final style = DefaultTextStyle.of(t.element(find.text('Hello')));
        expect(style.style.color, colors.bandInk);
      });
    }

    testWidgets('uplift: padding wraps the child', (t) async {
      await t.pumpWidget(
        _host(
          const BandSurface(padding: EdgeInsets.all(16), child: Text('x')),
        ),
      );
      expect(
        t.getTopLeft(find.text('x')) - t.getTopLeft(find.byType(BandSurface)),
        const Offset(16, 16),
      );
    });
  });

  group('TintGridSurface', () {
    for (final dark in [false, true]) {
      testWidgets('LRN-01: tint grid paints the grid alone ($dark)', (t) async {
        final colors = dark ? AppColors.dark : AppColors.light;
        await t.pumpWidget(
          _host(const TintGridSurface(child: Text('Head')), dark: dark),
        );
        final painter = t
            .widgetList<CustomPaint>(
              find.descendant(
                of: find.byType(TintGridSurface),
                matching: find.byType(CustomPaint),
              ),
            )
            .map((p) => p.painter)
            .whereType<BandPainter>()
            .single;
        expect(painter.grid, colors.tintGrid);
        expect(painter.glow, isNull);
        expect(find.text('Head'), findsOneWidget);
      });
    }
  });

  group('RisingCurveProgress', () {
    testWidgets('uplift: reduced motion shows the end state at once', (
      t,
    ) async {
      await t.pumpWidget(
        _host(
          const RisingCurveProgress(
            value: .225,
            semanticLabel: '9 of 40 topics passed',
          ),
          reduced: true,
        ),
      );
      expect(_curve(t).fraction, .225);
    });

    testWidgets('uplift: draws once from 0 to the value', (t) async {
      await t.pumpWidget(
        _host(
          const RisingCurveProgress(
            value: .5,
            semanticLabel: 'Half',
            ground: RisingCurveGround.onBand,
          ),
        ),
      );
      expect(_curve(t).fraction, 0);
      await t.pump(const Duration(milliseconds: 300));
      expect(_curve(t).fraction, inExclusiveRange(0, .5));
      await t.pumpAndSettle();
      expect(_curve(t).fraction, .5);
      expect(_curve(t).solid, AppColors.light.bandAccent);
    });

    testWidgets('uplift: on a surface it uses the rail colour', (t) async {
      await t.pumpWidget(
        _host(
          const RisingCurveProgress(value: .3, semanticLabel: 'x'),
          reduced: true,
        ),
      );
      expect(_curve(t).solid, AppColors.light.rail);
      expect(_curve(t).ghost, AppColors.light.lineStrong);
    });

    testWidgets('uplift: out-of-range and non-finite values are clamped', (
      t,
    ) async {
      await t.pumpWidget(
        _host(
          const RisingCurveProgress(value: 4, semanticLabel: 'x'),
          reduced: true,
        ),
      );
      expect(_curve(t).fraction, 1);
      await t.pumpWidget(
        _host(
          const RisingCurveProgress(value: double.nan, semanticLabel: 'x'),
          reduced: true,
        ),
      );
      expect(_curve(t).fraction, 0);
    });

    testWidgets('uplift: exposes only the semantic label', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(
        _host(
          const RisingCurveProgress(
            value: .225,
            semanticLabel: '9 of 40 topics passed',
          ),
          reduced: true,
        ),
      );
      expect(find.bySemanticsLabel('9 of 40 topics passed'), findsOneWidget);
      handle.dispose();
    });
  });

  group('PathRail', () {
    testWidgets('uplift: passed disc shows its number on navy', (t) async {
      await t.pumpWidget(
        _host(
          const PathRailDisc(state: PathDiscState.passed, label: '1.2'),
        ),
      );
      expect(find.text('1.2'), findsOneWidget);
      expect(t.getSize(find.byType(PathRailDisc)), const Size.square(40));
      final deco =
          t
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(PathRailDisc),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(deco.color, AppColors.light.band);
    });

    testWidgets('uplift: current disc has a soft outer ring', (t) async {
      await t.pumpWidget(
        _host(
          const PathRailDisc(state: PathDiscState.current, label: '1.4'),
        ),
      );
      final deco =
          t
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(PathRailDisc),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(deco.boxShadow, hasLength(1));
      expect(find.text('1.4'), findsOneWidget);
    });

    testWidgets('LRN-01: open disc shows its number without the outer ring', (
      t,
    ) async {
      await t.pumpWidget(
        _host(const PathRailDisc(state: PathDiscState.open, label: '1.6')),
      );
      final deco =
          t
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(PathRailDisc),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(deco.boxShadow, isNull);
      expect(deco.color, AppColors.light.background);
      expect(find.text('1.6'), findsOneWidget);
    });

    testWidgets('uplift: locked disc shows the lock icon, not the number', (
      t,
    ) async {
      await t.pumpWidget(
        _host(
          const PathRailDisc(state: PathDiscState.locked, label: '1.5'),
        ),
      );
      expect(find.byIcon(AppIcons.locked), findsOneWidget);
      expect(find.text('1.5'), findsNothing);
    });

    testWidgets('uplift: rail fills to the fraction (reduced: at once)', (
      t,
    ) async {
      await t.pumpWidget(
        _host(
          const SizedBox(
            height: 200,
            child: PathRailLine(fraction: .4),
          ),
          reduced: true,
        ),
      );
      expect(_fill(t), .4);
    });

    testWidgets('uplift: rail animates once from empty', (t) async {
      await t.pumpWidget(
        _host(
          const SizedBox(
            height: 200,
            child: PathRailLine(fraction: .6),
          ),
        ),
      );
      expect(_fill(t), 0);
      await t.pumpAndSettle();
      expect(_fill(t), .6);
    });
  });

  group('UnlockCelebration', () {
    testWidgets('uplift: reduced motion parks the Lottie on its last frame', (
      t,
    ) async {
      await t.pumpWidget(_host(const UnlockCelebration(), reduced: true));
      await t.pumpAndSettle();
      final lottie = t.widget<LottieBuilder>(find.byType(LottieBuilder));
      expect(lottie.controller!.value, 1);
    });

    testWidgets('uplift: plays once to the end and then rests', (t) async {
      await t.pumpWidget(_host(const UnlockCelebration()));
      await t.pumpAndSettle();
      final lottie = t.widget<LottieBuilder>(find.byType(LottieBuilder));
      expect(lottie.controller!.value, 1);
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('uplift: decorative, excluded from semantics', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(const UnlockCelebration(), reduced: true));
      await t.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(UnlockCelebration),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      handle.dispose();
    });
  });
}
