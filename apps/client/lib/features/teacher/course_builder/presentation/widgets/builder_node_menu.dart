import 'dart:async';

import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/features/teacher/videos/presentation/teacher_videos_copy.dart';

/// The ⋮ menu of a unit, topic or subtopic row. Move up/down are disabled
/// when [onMoveUp]/[onMoveDown] are null; [moveHint] explains why in a
/// tooltip when reordering is switched off by a filter.
class BuilderNodeMenu extends StatelessWidget {
  const BuilderNodeMenu({
    required this.id,
    required this.code,
    required this.busy,
    required this.inUse,
    required this.onRename,
    required this.onDelete,
    this.onMoveUp,
    this.onMoveDown,
    this.moveHint,
    this.onNotes,
    this.onVideos,
    super.key,
  });
  final String id;
  final String code;
  final bool busy;
  final bool inUse;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final String? moveHint;
  final VoidCallback? onNotes;
  final VoidCallback? onVideos;

  Widget _hinted(Widget child) =>
      moveHint == null ? child : Tooltip(message: moveHint, child: child);

  Future<void> _open(BuildContext buttonContext) async {
    final button = buttonContext.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(buttonContext).context.findRenderObject()! as RenderBox;
    final origin = button.localToGlobal(Offset.zero, ancestor: overlay);
    final value = await showMenu<String>(
      context: buttonContext,
      position: RelativeRect.fromRect(
        origin & button.size,
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(value: 'rename', child: Text('Rename')),
        PopupMenuItem(
          key: ValueKey('move-up-$id'),
          value: 'up',
          enabled: onMoveUp != null,
          child: _hinted(const Text('Move up')),
        ),
        PopupMenuItem(
          key: ValueKey('move-down-$id'),
          value: 'down',
          enabled: onMoveDown != null,
          child: _hinted(const Text('Move down')),
        ),
        if (onNotes != null)
          const PopupMenuItem(value: 'notes', child: Text('Notes\u2026')),
        if (onVideos != null)
          const PopupMenuItem(
            value: 'videos',
            child: Text(TeacherVideosCopy.menu),
          ),
        PopupMenuItem(
          value: 'delete',
          enabled: !inUse,
          child: inUse
              ? const ListTile(
                  enabled: false,
                  contentPadding: EdgeInsets.zero,
                  title: Text('Delete'),
                  subtitle: Text('In use'),
                  trailing: Icon(AppIcons.info),
                )
              : const Text('Delete'),
        ),
      ],
    );
    switch (value) {
      case 'rename':
        onRename();
      case 'up':
        onMoveUp?.call();
      case 'down':
        onMoveDown?.call();
      case 'notes':
        onNotes?.call();
      case 'videos':
        onVideos?.call();
      case 'delete':
        onDelete();
    }
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => IconButton(
      key: ValueKey('menu-$id'),
      onPressed: busy ? null : () => unawaited(_open(context)),
      icon: Icon(AppIcons.more, semanticLabel: 'More actions $code'),
    ),
  );
}
