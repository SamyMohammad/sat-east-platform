import 'package:flutter/material.dart';

import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_copy.dart';
import 'package:sat_east_client/shared/widgets/band_surface.dart';
import 'package:sat_east_client/shared/widgets/rising_curve_progress.dart';
import 'package:sat_east_client/shared/widgets/unlock_celebration.dart';

/// The quiz-pass moment (ADR-010): navy band, a visual, the heading naming
/// the passed topic and, when the next topic is open, a line saying so. The
/// unlock Lottie plays only when that line shows; otherwise (last topic, or
/// the next topic needs access) a static, fully drawn rising curve stands in,
/// so no lock opens on something that stays locked.
class QuizPassBand extends StatelessWidget {
  const QuizPassBand({
    required this.report,
    super.key,
    this.topicTitle,
    this.accessApp,
  });

  final QuizReport report;
  final String? topicTitle;

  /// Access app: no activation lede (null follows `Env.isAccessApp`).
  final bool? accessApp;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final wide =
        AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
        AppLayout.expanded;
    final short = MediaQuery.sizeOf(context).height < AppSize.shortWindow;
    final next = report.nextNeedsAccess ? null : report.nextTopic;
    final lede = next != null
        ? QuizCopy.nextOpenLede
        : report.nextNeedsAccess && !(accessApp ?? Env.isAccessApp)
        ? QuizCopy.nextNeedsAccessLede
        : null;
    final visualWidth = short
        ? AppSize.unlockWidthShort
        : wide
        ? AppSize.unlockWidthWide
        : AppSize.unlockWidth;
    return BandSurface(
      padding: EdgeInsets.symmetric(
        horizontal: wide ? AppSpace.s8 : AppSpace.s4,
        vertical: short
            ? AppSpace.s4
            : wide
            ? AppSpace.s16
            : AppSpace.s8,
      ),
      child: Column(
        children: [
          if (next != null)
            UnlockCelebration(width: visualWidth)
          else
            ExcludeSemantics(
              child: SizedBox(
                width: visualWidth,
                child: RisingCurveProgress(
                  value: 1,
                  semanticLabel: '',
                  ground: RisingCurveGround.onBand,
                  height:
                      visualWidth * AppSize.unlockHeight / AppSize.unlockWidth,
                ),
              ),
            ),
          const SizedBox(height: AppSpace.s2),
          Semantics(
            header: true,
            child: Text(
              QuizCopy.passedHeading(topicTitle),
              textAlign: TextAlign.center,
              style: wide && !short
                  ? AppType.pageTitleDesktop
                  : AppType.pageTitle,
            ),
          ),
          if (next != null) ...[
            const SizedBox(height: AppSpace.s3),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpace.s2,
              children: [
                Icon(
                  AppIcons.unlocked,
                  size: AppSize.iconStatus,
                  color: colors.bandAccent,
                ),
                Flexible(
                  child: Text(
                    QuizCopy.nextOpen(next.title),
                    textAlign: TextAlign.center,
                    style: textTheme.labelLarge?.copyWith(
                      color: colors.bandAccent,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (lede != null) ...[
            const SizedBox(height: AppSpace.s2),
            Text(
              lede,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: colors.bandInk2),
            ),
          ],
        ],
      ),
    );
  }
}
