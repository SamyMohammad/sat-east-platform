import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';

/// Colours and icon of a [MasteryBand]; colour never stands alone, the word
/// and icon always come with it.
extension MasteryBandStyle on MasteryBand {
  Color color(AppColors colors) => switch (this) {
    MasteryBand.weak => colors.incorrect,
    MasteryBand.building => colors.warning,
    MasteryBand.strong => colors.correct,
    MasteryBand.thin => colors.inkTertiary,
  };

  /// Fill of a missed-answers bar: warm for weak and building, `rail`
  /// otherwise (a strong skill's few misses are not an alarm).
  Color missBar(AppColors colors) => switch (this) {
    MasteryBand.weak => colors.incorrect,
    MasteryBand.building => colors.warning,
    MasteryBand.strong || MasteryBand.thin => colors.rail,
  };

  IconData get icon => switch (this) {
    MasteryBand.weak => AppIcons.masteryWeak,
    MasteryBand.building => AppIcons.masteryBuilding,
    MasteryBand.strong => AppIcons.masteryStrong,
    MasteryBand.thin => AppIcons.masteryThin,
  };
}

/// Flat status: band icon plus band word, both in the band colour (the
/// mock's `.status`). Colour never stands alone.
class MasteryBandStatus extends StatelessWidget {
  const MasteryBandStatus(this.band, {super.key});

  final MasteryBand band;

  @override
  Widget build(BuildContext context) {
    final color = band.color(context.appColors);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpace.s1,
      children: [
        ExcludeSemantics(
          child: Icon(band.icon, size: AppSize.iconStatus, color: color),
        ),
        Flexible(
          child: Text(
            SkillsCopy.band(band),
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
