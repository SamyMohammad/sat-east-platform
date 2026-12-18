import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_lock_line.dart';

/// The topic's handouts, one row each; locked until the video is watched.
class TopicNotesStep extends StatelessWidget {
  const TopicNotesStep({
    required this.notes,
    this.onOpen,
    this.lockedByVideo = false,
    super.key,
  });
  final List<TopicNote> notes;
  final bool lockedByVideo;
  final ValueChanged<TopicNote>? onOpen;
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lockedByVideo) const TopicLockLine(TopicCopy.watchVideoFirst),
        for (final note in notes)
          ListTile(
            contentPadding: EdgeInsets.zero,
            horizontalTitleGap: AppSpace.s3,
            leading: Icon(
              AppIcons.notes,
              size: AppSize.iconSmall,
              color: colors.inkSecondary,
            ),
            title: Text(note.title, textDirection: TextDirection.ltr),
            subtitle: note.subtopicTitle == null && note.pageCount == null
                ? null
                : Text(
                    [
                      if (note.subtopicTitle != null) note.subtopicTitle!,
                      if (note.pageCount != null) '${note.pageCount} pages',
                    ].join(' · '),
                  ),
            trailing: const Icon(AppIcons.next),
            enabled: !lockedByVideo,
            onTap: lockedByVideo || onOpen == null ? null : () => onOpen!(note),
          ),
      ],
    );
  }
}
