import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_icons.dart';

enum AppShellDestination {
  home('Home', AppIcons.home, AppIcons.home),
  courses('Courses', AppIcons.courses, AppIcons.courses),
  skills('Skills', AppIcons.skills, AppIcons.skills),
  mockExams(
    'Mock exams',
    AppIcons.mockExams,
    AppIcons.mockExams,
    compactLabel: 'Mocks',
  ),
  profile('Profile', AppIcons.profile, AppIcons.profile);

  const AppShellDestination(
    this.label,
    this.icon,
    this.selectedIcon, {
    String? compactLabel,
  }) : compactLabel = compactLabel ?? label;

  static const int destinationCount = 5;

  final String label;

  /// Short label for the bottom bar, so every item stays on a single line
  /// and the icons line up.
  final String compactLabel;
  String get shortcutTooltip => '$label (Ctrl+${index + 1})';

  final IconData icon;
  final IconData selectedIcon;
}
