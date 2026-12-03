import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Layout constants shared by the Skills widgets.
abstract final class SkillsLayout {
  /// Below this width (of the widget's own box) the radar moves its labels
  /// into a legend.
  static const double narrowWidth = 420;

  /// From this page width the screen splits into a main and a side column.
  static const double twoColumnWidth = AppSize.pageHeadSplit;

  /// Main (costly, missed, radar) to side (trend, all skills) column ratio.
  static const int mainFlex = 7;
  static const int sideFlex = 5;
}
