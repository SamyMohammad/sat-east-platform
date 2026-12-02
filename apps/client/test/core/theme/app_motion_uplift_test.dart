import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';

Widget _host(Widget Function(BuildContext) build, {required bool reduced}) =>
    MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(builder: build),
      ),
    );

void main() {
  test('uplift: one-shot durations are fixed', () {
    expect(AppMotion.curveDraw, const Duration(milliseconds: 1100));
    expect(AppMotion.railFill, const Duration(milliseconds: 900));
    expect(AppMotion.celebration, const Duration(milliseconds: 1800));
  });

  for (final reduced in [true, false]) {
    testWidgets(
      'uplift: new durations resolve ${reduced ? 'to zero' : 'unchanged'}',
      (t) async {
        await t.pumpWidget(
          _host((context) {
            for (final d in [
              AppMotion.curveDraw,
              AppMotion.railFill,
              AppMotion.celebration,
            ]) {
              expect(
                AppMotion.resolve(context, d),
                reduced ? Duration.zero : d,
              );
            }
            return const SizedBox();
          }, reduced: reduced),
        );
      },
    );

    testWidgets(
      'uplift: chartMotion ${reduced ? 'is zero' : 'keeps the signature time'}',
      (t) async {
        await t.pumpWidget(
          _host((context) {
            final motion = AppMotion.chartMotion(context);
            expect(
              motion.duration,
              reduced ? Duration.zero : AppMotion.signature,
            );
            expect(motion.curve, AppMotion.emphasized);
            return const SizedBox();
          }, reduced: reduced),
        );
      },
    );
  }

  testWidgets('uplift: reveal returns the child untouched when reduced', (
    t,
  ) async {
    const child = SizedBox(key: ValueKey('c'));
    await t.pumpWidget(
      _host((context) => AppMotion.reveal(context, child), reduced: true),
    );
    expect(find.byType(Animate), findsNothing);
    expect(find.byKey(const ValueKey('c')), findsOneWidget);
  });

  testWidgets('uplift: reveal animates once and then rests', (t) async {
    await t.pumpWidget(
      _host(
        (context) => AppMotion.reveal(context, const SizedBox(width: 10)),
        reduced: false,
      ),
    );
    expect(find.byType(Animate), findsOneWidget);
    await t.pumpAndSettle();
    expect(t.hasRunningAnimations, isFalse);
  });
}
