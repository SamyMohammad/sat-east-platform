import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The topic's lessons: one row per video with its length and a status word
/// (a thin bar shows only while a video is partly watched). When [resume] is
/// set, the primary button opens it.
class TopicVideoStep extends StatelessWidget {
  const TopicVideoStep({
    required this.videos,
    required this.topicTitle,
    super.key,
    this.onOpen,
    this.resume,
  });

  final List<TopicVideo> videos;
  final String topicTitle;
  final ValueChanged<TopicVideo>? onOpen;
  final TopicVideo? resume;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final target = resume;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (target != null && onOpen != null) ...[
          LoadingButton(
            label: target.pct > 0
                ? TopicCopy.resumeVideo
                : TopicCopy.watchVideo,
            icon: AppIcons.play,
            onPressed: () => onOpen!(target),
          ),
          const SizedBox(height: AppSpace.s2),
        ],
        for (final video in videos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            horizontalTitleGap: AppSpace.s3,
            leading: Icon(
              TopicCopy.isWatched(video) ? AppIcons.stepDone : AppIcons.play,
              size: AppSize.iconSmall,
              color: colors.inkSecondary,
            ),
            title: Text(video.title, textDirection: TextDirection.ltr),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.s1,
              children: [
                Text(TopicCopy.videoMeta(video, topicTitle)),
                if (!TopicCopy.isWatched(video) && video.pct > 0)
                  ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: (video.pct / 100).clamp(0.0, 1.0),
                      minHeight: AppSize.miniStep,
                      backgroundColor: colors.line,
                      color: colors.brand,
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
