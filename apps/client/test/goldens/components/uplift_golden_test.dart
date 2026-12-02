@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/shared/widgets/band_surface.dart';
import 'package:sat_east_client/shared/widgets/path_rail.dart';
import 'package:sat_east_client/shared/widgets/rising_curve_progress.dart';
import 'package:sat_east_client/shared/widgets/unlock_celebration.dart';

import '../golden_harness.dart';

/// Renders [child] with animations disabled so goldens capture end states.
Widget _reduced(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: true),
    child: child,
  ),
);

Widget _bandSheet() => BandSurface(
  padding: const EdgeInsets.all(AppSpace.s6),
  child: Builder(
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Good evening, Sara',
          style: Theme.of(
            context,
          ).textTheme.bodyLarge!.copyWith(color: context.appColors.bandInk2),
        ),
        const SizedBox(height: AppSpace.s2),
        const Text('Systems of linear equations', style: AppType.displayHero),
        const SizedBox(height: AppSpace.s6),
        const RisingCurveProgress(
          value: .225,
          semanticLabel: '9 of 40 topics passed',
          ground: RisingCurveGround.onBand,
          height: 96,
        ),
      ],
    ),
  ),
);

Widget _curveSheet() => const Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  spacing: AppSpace.s6,
  children: [
    RisingCurveProgress(value: 0, semanticLabel: 'None passed'),
    RisingCurveProgress(value: .225, semanticLabel: '9 of 40 topics passed'),
    RisingCurveProgress(value: .7, semanticLabel: '28 of 40 topics passed'),
    RisingCurveProgress(value: 1, semanticLabel: 'All topics passed'),
  ],
);

Widget _railSheet() => const Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  spacing: AppSpace.s6,
  children: [
    SizedBox(
      height: 200,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s4,
        children: [
          SizedBox(
            width: AppSize.pathDisc,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  top: 20,
                  bottom: 20,
                  child: PathRailLine(fraction: .5),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    PathRailDisc(state: PathDiscState.passed, label: '1.1'),
                    PathRailDisc(state: PathDiscState.current, label: '1.2'),
                    PathRailDisc(state: PathDiscState.locked, label: '1.3'),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: Text('Passed, current and locked topics on the rail'),
          ),
        ],
      ),
    ),
    BandSurface(
      padding: EdgeInsets.all(AppSpace.s4),
      child: PathRailLine(
        fraction: .4,
        axis: Axis.horizontal,
        ground: PathRailGround.onBand,
      ),
    ),
  ],
);

Widget _unlockSheet() => const BandSurface(
  padding: EdgeInsets.all(AppSpace.s6),
  child: Center(child: UnlockCelebration()),
);

void main() {
  final sheets = <String, Widget Function()>{
    'band_surface': _bandSheet,
    'rising_curve': _curveSheet,
    'path_rail': _railSheet,
    'unlock_celebration': _unlockSheet,
  };
  for (final entry in sheets.entries) {
    for (final width in goldenWidths) {
      for (final brightness in Brightness.values) {
        final name = '${entry.key}_${brightness.name}_${width.toInt()}';
        testWidgets('uplift: golden $name', (t) async {
          if (entry.key == 'unlock_celebration') {
            // Load the Lottie composition (real asset IO) before pumping.
            await t.runAsync(() => AssetLottie(UnlockCelebration.asset).load());
          }
          await expectGolden(
            t,
            name: name,
            child: _reduced(entry.value()),
            width: width,
            brightness: brightness,
          );
        });
      }
    }
  }
}
