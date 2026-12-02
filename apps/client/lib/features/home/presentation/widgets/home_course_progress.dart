import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';
import 'package:sat_east_client/shared/widgets/rising_curve_progress.dart';

double _fraction(HomeReady summary) =>
    summary.total == 0 ? 0 : summary.passed / summary.total;

String _label(HomeReady summary) =>
    HomeCopy.progress(summary.passed, summary.total);

/// "9 of 40 topics passed": the count as a numeral, the rest as text.
class _PassedLabel extends StatelessWidget {
  const _PassedLabel({
    required this.summary,
    required this.numeral,
    required this.tail,
  });
  final HomeReady summary;
  final TextStyle numeral;
  final TextStyle? tail;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '${summary.passed}', style: numeral),
        TextSpan(text: ' ${HomeCopy.progressTail(summary.total)}', style: tail),
      ],
    ),
  );
}

/// Course progress card in the hero's right column (container >= 900px).
class HomeCurveCard extends StatelessWidget {
  const HomeCurveCard({required this.summary, super.key});
  final HomeReady summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    final next = summary.nextTopicTitle;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.lerp(
          colors.band,
          Colors.black,
          .35,
        )!.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(AppRadius.overlay),
        border: Border.all(
          color: colors.bandAccent.withValues(alpha: .14),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s3,
          children: [
            _PassedLabel(
              summary: summary,
              numeral: AppType.numeralMedium.copyWith(color: colors.bandInk),
              tail: theme.textTheme.bodyMedium?.copyWith(
                color: colors.bandInk2,
              ),
            ),
            RisingCurveProgress(
              value: _fraction(summary),
              semanticLabel: _label(summary),
              ground: RisingCurveGround.onBand,
              height: 120,
            ),
            if (next != null)
              Text(
                HomeCopy.nextUnlock(next, summary.topic.title),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.bandInk2,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Course progress strip below the band on phones and tablets.
class HomeCourseStrip extends StatelessWidget {
  const HomeCourseStrip({required this.summary, super.key});
  final HomeReady summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s4,
        vertical: AppSpace.s5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s3,
        children: [
          _PassedLabel(
            summary: summary,
            numeral: AppType.numeralSmall.copyWith(color: colors.ink),
            tail: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: colors.inkSecondary),
          ),
          RisingCurveProgress(
            value: _fraction(summary),
            semanticLabel: _label(summary),
          ),
        ],
      ),
    );
  }
}
