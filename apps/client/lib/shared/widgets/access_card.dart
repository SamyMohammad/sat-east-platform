import 'package:flutter/material.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/shared/widgets/app_status_frame.dart';
import 'package:sat_east_client/shared/widgets/contact_teacher_button.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The access app's "no course" and "access ended" card: what happened and
/// what the student can do. Never anything about buying or activating.
class AccessCard extends StatelessWidget {
  const AccessCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.onCheckAgain,
    super.key,
    this.onTryFreeTopic,
    this.onSignOut,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onCheckAgain;
  final VoidCallback? onTryFreeTopic;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) => AppStatusFrame(
    icon: icon,
    title: title,
    message: message,
    actions: [
      LoadingButton(label: LearningCopy.checkAgain, onPressed: onCheckAgain),
      if (onTryFreeTopic case final open?)
        LoadingButton(
          label: LearningCopy.tryFreeTopic,
          variant: AppButtonVariant.secondary,
          onPressed: open,
        ),
      if (ContactTeacherButton.isAvailable) const ContactTeacherButton(),
      if (onSignOut case final signOut?)
        LoadingButton(
          label: LearningCopy.signOut,
          variant: AppButtonVariant.tertiary,
          onPressed: signOut,
        ),
    ],
  );
}
