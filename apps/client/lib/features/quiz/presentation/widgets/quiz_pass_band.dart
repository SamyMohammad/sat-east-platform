import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_copy.dart';
import 'package:sat_east_client/shared/widgets/band_surface.dart';
import 'package:sat_east_client/shared/widgets/unlock_celebration.dart';

/// The quiz-pass moment (ADR-010): navy band, the unlock Lottie, the heading
/// naming the passed topic and, when the next topic is open, a line saying so.
class QuizPassBand extends StatelessWidget {
  const QuizPassBand({required this.report, super.key, this.topicTitle});

  final QuizReport report;
  final String? topicTitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;
    final wide =
        AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
        AppLayout.expanded;
    final next = report.nextNeedsAccess ? null : report.nextTopic;
    final lede = next != null
        ? QuizCopy.nextOpenLede
        : report.nextNeedsAccess
        ? QuizCopy.nextNeedsAccessLede
        : null;
    return BandSurface(
      padding: wide
          ? const EdgeInsets.symmetric(
              horizontal: AppSpace.s8,
              vertical: AppSpace.s16,
            )
          : const EdgeInsets.symmetric(
              horizontal: AppSpace.s4,
              vertical: AppSpace.s8,
            ),
      child: Column(
        children: [
          UnlockCelebration(
            width: wide ? AppSize.unlockWidthWide : AppSize.unlockWidth,
          ),
          const SizedBox(height: AppSpace.s2),
          Semantics(
            header: true,
            child: Text(
              QuizCopy.passedHeading(topicTitle),
              textAlign: TextAlign.center,
              style: wide ? AppType.pageTitleDesktop : AppType.pageTitle,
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
