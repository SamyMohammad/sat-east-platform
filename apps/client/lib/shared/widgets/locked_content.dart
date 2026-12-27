import 'package:flutter/material.dart';

import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';

/// A video or a PDF a course rule keeps closed: it says what opens it and
/// leads back. Retrying cannot help, so it is not offered.
class LockedContent extends StatelessWidget {
  const LockedContent({
    required this.code,
    required this.noun,
    required this.onBack,
    super.key,
  });

  static const Set<String> _codes = {
    ErrorCodes.topicLocked,
    ErrorCodes.videoNeeded,
    ErrorCodes.accessExpired,
    ErrorCodes.notEnrolled,
    // What the server answers first when the course is closed to the account.
    ErrorCodes.forbidden,
  };

  static bool handles(String code) => _codes.contains(code);

  final String code;

  /// "this video", "these notes".
  final String noun;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: AppIcons.locked,
    title: switch (code) {
      ErrorCodes.accessExpired => LearningCopy.expiredTitle,
      ErrorCodes.notEnrolled => LearningCopy.notEnrolledTitle,
      ErrorCodes.forbidden => LearningCopy.notAvailable,
      _ => LearningCopy.lockedTitle,
    },
    message: switch (code) {
      ErrorCodes.accessExpired => LearningCopy.expiredBody,
      ErrorCodes.notEnrolled => LearningCopy.enrollToOpen(noun),
      ErrorCodes.forbidden => LearningCopy.accessToOpen(noun),
      ErrorCodes.videoNeeded => LearningCopy.videoToOpen(noun),
      _ => LearningCopy.quizToOpen(noun),
    },
    actionLabel: LearningCopy.backToTopic,
    onAction: onBack,
  );
}
