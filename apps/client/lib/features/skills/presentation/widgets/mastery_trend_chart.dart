import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/presentation/skills_copy.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/chart_dash.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/skills_section.dart';
import 'package:sat_east_client/shared/widgets/app_chart_theme.dart';

/// Weekly mastery: title and change since the first week, the current value
/// in Domine and the line chart; a plain sentence while there is too little
/// data for a trend (fewer than two weeks).
class MasteryTrendSection extends StatelessWidget {
  const MasteryTrendSection({
    required this.trend,
    required this.summary,
    this.rule = SkillsSectionRule.thin,
    super.key,
  });

  final List<TrendPoint> trend;
  final SkillsSummary summary;
  final SkillsSectionRule rule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final hasTrend = trend.length >= 2;
    return SkillsSection(
      rule: rule,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s3,
            runSpacing: AppSpace.s1,
            children: [
              const SkillsSectionTitle(SkillsCopy.trendTitle),
              if (hasTrend) _Delta(points: trend),
            ],
          ),
          if (hasTrend) ...[
            const SizedBox(height: AppSpace.s1),
            Text(
              SkillsCopy.trendScore(trend.last.mastery),
              key: const ValueKey('trend-current'),
              style: AppType.numeralMedium.copyWith(color: colors.ink),
            ),
            const SizedBox(height: AppSpace.s2),
            MasteryTrendChart(points: trend, passMark: summary.passMark),
          ] else ...[
            const SizedBox(height: AppSpace.s2),
            Text(
              _thinCopy(),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.inkSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _thinCopy() {
    final min = summary.trendMinAnswers;
    final missing = min == null ? 0 : min - summary.gradedAnswers;
    return missing > 0
        ? SkillsCopy.trendNeedsAnswers(missing)
        : SkillsCopy.trendKeepPractising;
  }
}

/// Change since the first week: icon plus words, never colour alone.
class _Delta extends StatelessWidget {
  const _Delta({required this.points});

  final List<TrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final change = points.spanDelta;
    if (change == null) return const SizedBox.shrink();
    final colors = context.appColors;
    final icon = switch (change) {
      0 => AppIcons.trendFlat,
      > 0 => AppIcons.moveUp,
      _ => AppIcons.moveDown,
    };
    return Row(
      key: const ValueKey('trend-delta'),
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpace.s1,
      children: [
        ExcludeSemantics(
          child: Icon(icon, size: AppSize.iconStatus, color: colors.ink),
        ),
        Flexible(
          child: Text(
            SkillsCopy.trendDelta(
              change,
              since: points.first.weekStart,
              until: points.last.weekStart,
            ),
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: colors.ink),
          ),
        ),
      ],
    );
  }
}

/// Weekly mean mastery as one `rail` line with a soft area, 0-100 on the y
/// axis, first and last week dated, and a dashed "Quiz pass mark NN%" line when
/// [passMark] is a valid 1-100 value. Static under reduced motion.
class MasteryTrendChart extends StatelessWidget {
  const MasteryTrendChart({required this.points, this.passMark, super.key});

  final List<TrendPoint> points;

  /// Quiz pass mark (percent); no line when null or outside 1-100.
  final int? passMark;

  static const double _height = 160;

  @override
  Widget build(BuildContext context) {
    final chart = AppChartTheme.of(context);
    final motion = AppMotion.chartMotion(context);
    final l10n = MaterialLocalizations.of(context);
    final first = points.first.weekStart;
    final spots = [
      for (final p in points)
        FlSpot(
          p.weekStart.difference(first).inDays.toDouble(),
          p.mastery.clamp(0, 100).toDouble(),
        ),
    ];
    final maxX = math.max(1, spots.last.x).toDouble();
    final mark = validStrongAt(passMark?.toDouble()) == null ? null : passMark;
    final labelHeight = MediaQuery.textScalerOf(
      context,
    ).scale(chart.axisLabel.fontSize! * (chart.axisLabel.height ?? 1));
    return Semantics(
      key: const ValueKey('mastery-trend-chart'),
      image: true,
      label: SkillsCopy.trendSemantics(points, passMark: mark),
      child: ExcludeSemantics(
        child: SizedBox(
          height: _height + labelHeight,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: maxX,
              minY: 0,
              maxY: 100,
              gridData: chart.grid,
              borderData: chart.border,
              titlesData: chart.titles(
                left: SideTitles(
                  showTitles: true,
                  interval: 50,
                  reservedSize: labelHeight * 2 + AppSpace.s2,
                  getTitlesWidget: (value, meta) => SideTitleWidget(
                    meta: meta,
                    fitInside: SideTitleFitInsideData.fromTitleMeta(
                      meta,
                      distanceFromEdge: 0,
                    ),
                    child: Text('${value.round()}', style: chart.axisLabel),
                  ),
                ),
                bottom: SideTitles(
                  showTitles: true,
                  interval: maxX,
                  reservedSize: labelHeight + AppSpace.s2,
                  getTitlesWidget: (value, meta) => SideTitleWidget(
                    meta: meta,
                    fitInside: SideTitleFitInsideData.fromTitleMeta(
                      meta,
                      distanceFromEdge: 0,
                    ),
                    child: Text(
                      l10n.formatShortMonthDay(
                        first.add(Duration(days: value.round())),
                      ),
                      style: chart.axisLabel,
                    ),
                  ),
                ),
              ),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  if (mark != null)
                    chart.passMark(
                      mark.toDouble(),
                      label: SkillsCopy.passMark(mark),
                    ),
                ],
              ),
              lineBarsData: [chart.line(spots)],
              lineTouchData: LineTouchData(touchTooltipData: chart.tooltip),
            ),
            duration: motion.duration,
            curve: motion.curve,
          ),
        ),
      ),
    );
  }
}
