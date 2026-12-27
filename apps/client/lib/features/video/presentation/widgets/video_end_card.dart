import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/video/presentation/video_copy.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Over the finished video: play it again, or go on.
class VideoEndCard extends StatelessWidget {
  const VideoEndCard({
    required this.onWatchAgain,
    required this.nextLabel,
    required this.onNext,
    super.key,
  });

  final VoidCallback onWatchAgain;
  final String nextLabel;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.s2),
      child: Material(
        color: context.appColors.surface,
        borderRadius: BorderRadius.circular(AppSpace.s3),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s3),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpace.s2,
            runSpacing: AppSpace.s2,
            children: [
              LoadingButton(label: nextLabel, onPressed: onNext),
              LoadingButton(
                label: VideoCopy.watchAgain,
                onPressed: onWatchAgain,
                variant: AppButtonVariant.secondary,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
