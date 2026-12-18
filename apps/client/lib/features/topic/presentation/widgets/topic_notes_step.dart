import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The topic's handouts, one row each. [current] adds the primary button that
/// opens the first one.
class TopicNotesStep extends StatelessWidget {
  const TopicNotesStep({
    required this.notes,
    super.key,
    this.onOpen,
    this.current = false,
  });

  final List<TopicNote> notes;
  final ValueChanged<TopicNote>? onOpen;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                : Text(TopicCopy.noteMeta(note)),
            trailing: const Icon(AppIcons.next),
            onTap: onOpen == null ? null : () => onOpen!(note),
          ),
        if (current && onOpen != null && notes.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s2),
          LoadingButton(
            label: TopicCopy.openNotes,
            onPressed: () => onOpen!(notes.first),
          ),
        ],
      ],
    );
  }
}
