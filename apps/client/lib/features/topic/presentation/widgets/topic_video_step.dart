import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';

/// The topic's lessons: one row per video with its length, how much was
/// watched and a thin progress bar.
class TopicVideoStep extends StatelessWidget {
  const TopicVideoStep({required this.videos, this.onOpen, super.key});

  final List<TopicVideo> videos;
  final ValueChanged<TopicVideo>? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final video in videos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            horizontalTitleGap: AppSpace.s3,
            leading: Icon(
              AppIcons.play,
              size: AppSize.iconSmall,
              color: colors.inkSecondary,
            ),
            title: Text(video.title, textDirection: TextDirection.ltr),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.s1,
              children: [
                Text(
                  TopicCopy.videoProgress(
                    video.durationS,
                    video.pct,
                    video.subtopicTitle,
                  ),
                ),
                ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: (video.pct / 100).clamp(0.0, 1.0),
                    minHeight: AppSize.miniStep,
                    backgroundColor: colors.line,
                    color: video.pct >= 100 ? colors.correct : colors.brand,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    trackGap: 0,
                    stopIndicatorRadius: 0,
                  ),
                ),
              ],
            ),
            trailing: const Icon(AppIcons.next),
            onTap: onOpen == null ? null : () => onOpen!(video),
          ),
      ],
    );
  }
}
