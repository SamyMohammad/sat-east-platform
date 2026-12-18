import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/course_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/topic_readiness.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/course_builder_readiness_copy.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_state.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_actions.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_node_menu.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_siblings.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_topic_row.dart';

const _reorderHint = 'Show all topics to reorder';

class BuilderTree extends StatelessWidget {
  const BuilderTree({
    required this.loaded,
    required this.onOpenTopic,
    super.key,
  });
  final CourseBuilderLoaded loaded;

  /// Called with a topic id when its row is tapped.
  final ValueChanged<String> onOpenTopic;

  bool get _busy => loaded.busyId != null;

  BuilderNodeMenu _menu(
    BuildContext context, {
    required NodeKind kind,
    required String id,
    required String code,
    required String title,
    required bool inUse,
    bool reorderable = true,
    BuilderTopic? topic,
  }) {
    final cubit = context.read<CourseBuilderCubit>();
    final position = loaded.tree!.position(kind, id);
    final canMove = reorderable && !_busy && position != null;
    return BuilderNodeMenu(
      id: id,
      code: code,
      busy: _busy,
      inUse: inUse,
      onRename: () => unawaited(
        promptTitle(context, 'Rename', initial: title).then((value) {
          if (value != null) unawaited(cubit.rename(kind, id, value));
        }),
      ),
      onDelete: () => unawaited(confirmDelete(context, kind, id, code, title)),
      onMoveUp: canMove && position.index > 0
          ? () => unawaited(cubit.moveUp(kind, id))
          : null,
      onMoveDown: canMove && position.index < position.count - 1
          ? () => unawaited(cubit.moveDown(kind, id))
          : null,
      moveHint: reorderable ? null : _reorderHint,
      onNotes: topic == null
          ? null
          : () => context.go(
              AppRoutes.teacherNotes(loaded.tree!.courseId, topic.id),
            ),
      onVideos: topic == null
          ? null
          : () => context.go(
              AppRoutes.teacherVideos(loaded.tree!.courseId, topic.id),
            ),
    );
  }

  Widget _units(BuildContext context, bool meter) {
    final tree = loaded.tree!;
    return BuilderSiblings<BuilderUnit>(
      kind: NodeKind.unit,
      parentId: tree.courseId,
      busy: _busy,
      children: tree.units,
      idOf: (unit) => unit.id,
      row: (unit, index, handle) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _UnitHeader(
            unit: unit,
            collapsed: loaded.isCollapsed(unit.id),
            meter: meter,
            hasTopics: tree.visibleTopics(unit.id, loaded.filter).isNotEmpty,
            handle: handle,
            menu: _menu(
              context,
              kind: NodeKind.unit,
              id: unit.id,
              code: '${index + 1}',
              title: unit.title,
              inUse: unit.inUse,
            ),
          ),
          if (!loaded.isCollapsed(unit.id)) _unitBody(context, unit, meter),
        ],
      ),
    );
  }

  Widget _unitBody(BuildContext context, BuilderUnit unit, bool meter) {
    final tree = loaded.tree!;
    final cubit = context.read<CourseBuilderCubit>();
    final visible = tree.visibleTopics(unit.id, loaded.filter);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (visible.isEmpty && unit.topics.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpace.s3),
            child: Text(
              'No topics match this filter.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        BuilderSiblings<BuilderTopic>(
          kind: NodeKind.topic,
          parentId: unit.id,
          busy: _busy,
          reorderEnabled: loaded.canReorderTopics(unit.id),
          disabledHint: _reorderHint,
          children: visible,
          idOf: (topic) => topic.id,
          row: (topic, index, handle) {
            final code = tree.codeOf(NodeKind.topic, topic.id)!;
            final selected = loaded.selectedTopicId == topic.id;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BuilderTopicRow(
                  topic: topic,
                  code: code,
                  selected: selected,
                  meter: meter,
                  handle: handle,
                  onOpen: () => onOpenTopic(topic.id),
                  menu: _menu(
                    context,
                    kind: NodeKind.topic,
                    id: topic.id,
                    code: code,
                    title: topic.title,
                    inUse: topic.inUse,
                    reorderable: loaded.canReorderTopics(unit.id),
                    topic: topic,
                  ),
                ),
                if (selected) _subtopics(context, topic, code),
              ],
            );
          },
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s2),
            child: OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => unawaited(
                      addNode(
                        context,
                        'Add topic',
                        (title) => cubit.addTopic(unit.id, title),
                      ),
                    ),
              icon: const Icon(AppIcons.add, size: AppSize.iconSmall),
              label: Text('Add topic to ${unit.title}'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _subtopics(BuildContext context, BuilderTopic topic, String prefix) {
    final cubit = context.read<CourseBuilderCubit>();
    final scheme = context.appColors;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BuilderSiblings<BuilderSubtopic>(
            kind: NodeKind.subtopic,
            parentId: topic.id,
            busy: _busy,
            children: topic.subtopics,
            idOf: (subtopic) => subtopic.id,
            row: (subtopic, index, handle) {
              final code = '$prefix.${index + 1}';
              return DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: scheme.line)),
                ),
                child: Row(
                  children: [
                    handle,
                    Text(
                      code,
                      style: AppType.count.copyWith(color: scheme.inkTertiary),
                    ),
                    const SizedBox(width: AppSpace.s2),
                    Expanded(
                      child: Text(
                        subtopic.title,
                        textDirection: TextDirection.ltr,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    _menu(
                      context,
                      kind: NodeKind.subtopic,
                      id: subtopic.id,
                      code: code,
                      title: subtopic.title,
                      inUse: subtopic.inUse,
                    ),
                  ],
                ),
              );
            },
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => unawaited(
                      addNode(
                        context,
                        'Add subtopic',
                        (title) => cubit.addSubtopic(topic.id, title),
                      ),
                    ),
              icon: const Icon(AppIcons.add, size: AppSize.iconSmall),
              label: const Text('Add subtopic'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final meter = box.maxWidth < AppSize.builderMeterBelow;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: context.appColors.surface,
          border: Border.all(color: context.appColors.line),
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _units(context, meter),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => unawaited(
                          addNode(
                            context,
                            'Add unit',
                            context.read<CourseBuilderCubit>().addUnit,
                          ),
                        ),
                  icon: const Icon(AppIcons.add),
                  label: const Text('Add unit'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _UnitHeader extends StatelessWidget {
  const _UnitHeader({
    required this.unit,
    required this.collapsed,
    required this.meter,
    required this.hasTopics,
    required this.handle,
    required this.menu,
  });
  final BuilderUnit unit;
  final bool collapsed;
  final bool meter;

  /// Column headers only make sense over visible topic rows.
  final bool hasTopics;
  final Widget handle;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final scheme = context.appColors;
    final theme = Theme.of(context);
    final head = theme.textTheme.labelMedium?.copyWith(
      color: scheme.inkTertiary,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.line)),
      ),
      child: Row(
        children: [
          handle,
          Expanded(
            child: Row(
              children: [
                IconButton(
                  key: ValueKey('unit-toggle-${unit.id}'),
                  tooltip: collapsed
                      ? 'Expand ${unit.title}'
                      : 'Collapse ${unit.title}',
                  onPressed: () =>
                      context.read<CourseBuilderCubit>().toggleUnit(unit.id),
                  icon: Icon(
                    collapsed ? AppIcons.next : AppIcons.collapse,
                    size: AppSize.iconSmall,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        unit.title,
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        pluralize(unit.topics.length, 'topic'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!meter && !collapsed && hasTopics) ...[
            for (final step in TopicStep.values)
              SizedBox(
                width: AppSize.builderStepCell,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(stepName(step), maxLines: 1, style: head),
                ),
              ),
            SizedBox(
              width: AppSize.builderStatus,
              child: Text('Status', textAlign: TextAlign.end, style: head),
            ),
          ],
          menu,
        ],
      ),
    );
  }
}
