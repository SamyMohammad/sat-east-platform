import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_title_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';

/// Asks for a title; null when cancelled.
Future<String?> promptTitle(
  BuildContext context,
  String label, {
  String? initial,
}) => showDialog<String>(
  context: context,
  builder: (_) => BuilderTitleDialog(label: label, initial: initial),
);

Future<void> addNode(
  BuildContext context,
  String label,
  Future<void> Function(String) action,
) async {
  final title = await promptTitle(context, label);
  if (context.mounted && title != null) {
    await action(title);
  }
}

Future<bool> confirmPublish(
  BuildContext context,
  String code,
  String title,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      title: 'Publish',
      content: Text(
        'Publish $code $title? Students on the path will see it.',
        textDirection: TextDirection.ltr,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Publish'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Future<void> confirmDelete(
  BuildContext context,
  NodeKind kind,
  String id,
  String code,
  String title,
) async {
  final cubit = context.read<CourseBuilderCubit>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      title: 'Delete',
      content: Text(
        "Delete $code $title? This can't be undone.",
        textDirection: TextDirection.ltr,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (!context.mounted || confirmed != true) return;
  await cubit.delete(kind, id);
}
