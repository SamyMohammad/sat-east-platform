import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// `fl_chart` styling from tokens only (DESIGN.md, Charts): hairline grid,
/// tertiary-ink axes, `rail` line and wash, `raised` tooltips. No chart
/// screen lives here; features compose these into their own charts and pass
/// `AppMotion.chartMotion(context)` for duration and curve.
@immutable
class AppChartTheme {
  const AppChartTheme({required this.colors, required this.axisLabel});

  factory AppChartTheme.of(BuildContext context) => AppChartTheme(
    colors: context.appColors,
    axisLabel: Theme.of(
      context,
    ).textTheme.labelSmall!.copyWith(color: context.appColors.inkTertiary),
  );

  final AppColors colors;

  /// Axis tick text.
  final TextStyle axisLabel;

  /// Horizontal hairlines only.
  FlGridData get grid => FlGridData(
    drawVerticalLine: false,
    getDrawingHorizontalLine: (_) =>
        FlLine(color: colors.line, strokeWidth: AppStroke.thin),
  );

  /// No outer frame.
  FlBorderData get border => FlBorderData(show: false);

  /// Left and bottom labels, none on top or right. Pass the label builders.
  FlTitlesData titles({
    required SideTitles left,
    required SideTitles bottom,
  }) => FlTitlesData(
    topTitles: const AxisTitles(),
    rightTitles: const AxisTitles(),
    leftTitles: AxisTitles(sideTitles: left),
    bottomTitles: AxisTitles(sideTitles: bottom),
  );

  /// The data line: `rail`, round joins, ground-filled dots, soft area wash.
  LineChartBarData line(List<FlSpot> spots) => LineChartBarData(
    spots: spots,
    color: colors.rail,
    barWidth: AppStroke.current,
    isStrokeCapRound: true,
    isStrokeJoinRound: true,
    dotData: FlDotData(
      getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
        radius: AppStroke.focusRing,
        color: colors.background,
        strokeWidth: AppStroke.strong,
        strokeColor: colors.rail,
      ),
    ),
    belowBarData: BarAreaData(
      show: true,
      color: colors.rail.withValues(alpha: .10),
    ),
  );

  /// Dashed pass-mark line at [y] in the correct colour, with [label] above
  /// its end when given.
  HorizontalLine passMark(double y, {String? label}) => HorizontalLine(
    y: y,
    color: colors.correct,
    strokeWidth: AppStroke.badge,
    dashArray: [AppStroke.dash.toInt(), AppStroke.dash.toInt()],
    label: HorizontalLineLabel(
      show: label != null,
      alignment: Alignment.topRight,
      padding: const EdgeInsets.only(bottom: AppSpace.s1),
      style: axisLabel.copyWith(
        color: colors.correct,
        fontWeight: FontWeight.w600,
      ),
      labelResolver: (_) => label ?? '',
    ),
  );

  /// Tooltip on a `raised` ground with `ink` text.
  LineTouchTooltipData get tooltip => LineTouchTooltipData(
    getTooltipColor: (_) => colors.raised,
    tooltipBorder: BorderSide(color: colors.line),
    getTooltipItems: (spots) => [
      for (final spot in spots)
        LineTooltipItem(
          spot.y.toStringAsFixed(0),
          axisLabel.copyWith(color: colors.ink),
        ),
    ],
  );
}
