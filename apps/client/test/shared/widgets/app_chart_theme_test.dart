import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/shared/widgets/app_chart_theme.dart';

void main() {
  for (final (name, theme, colors) in [
    ('light', AppTheme.light(), AppColors.light),
    ('dark', AppTheme.dark(), AppColors.dark),
  ]) {
    testWidgets('uplift: chart theme reads tokens ($name)', (t) async {
      late AppChartTheme chart;
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) {
              chart = AppChartTheme.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(chart.axisLabel.color, colors.inkTertiary);
      expect(chart.grid.drawVerticalLine, isFalse);
      expect(chart.grid.getDrawingHorizontalLine(0).color, colors.line);
      expect(chart.border.show, isFalse);

      final line = chart.line(const [FlSpot(0, 1), FlSpot(1, 2)]);
      expect(line.color, colors.rail);
      expect(line.belowBarData.color!.a, lessThan(.2));
      final dot =
          line.dotData.getDotPainter(
                const FlSpot(0, 1),
                0,
                line,
                0,
              )
              as FlDotCirclePainter;
      expect(dot.color, colors.background);
      expect(dot.strokeColor, colors.rail);

      expect(chart.passMark(70).color, colors.correct);
      expect(chart.passMark(70).y, 70);
      expect(chart.passMark(70).label.show, isFalse);
      final labelled = chart.passMark(70, label: 'Pass mark 70%');
      expect(labelled.label.show, isTrue);
      expect(labelled.label.labelResolver(labelled), 'Pass mark 70%');
      expect(labelled.label.style?.color, colors.correct);
      expect(
        chart.tooltip.getTooltipColor(LineBarSpot(line, 0, line.spots[0])),
        colors.raised,
      );

      final titles = chart.titles(
        left: const SideTitles(showTitles: true),
        bottom: const SideTitles(showTitles: true),
      );
      expect(titles.topTitles.sideTitles.showTitles, isFalse);
      expect(titles.rightTitles.sideTitles.showTitles, isFalse);
      expect(titles.leftTitles.sideTitles.showTitles, isTrue);
    });
  }
}
