import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/builder_topic.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/topic_readiness.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/course_builder_readiness_copy.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_actions.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_status.dart';

/// What the selected topic still needs: summary, the five-step checklist,
/// free preview and publish. [topic] null shows the "pick a topic" hint.
class TopicDetailPanel extends StatefulWidget {
  const TopicDetailPanel({
    required this.courseId,
    required this.topic,
    required this.code,
    required this.busy,
    required this.showWarning,
    super.key,
  });
  final String courseId;
  final BuilderTopic? topic;
  final String? code;
  final bool busy;
  final bool showWarning;

  @override
  State<TopicDetailPanel> createState() => _TopicDetailPanelState();
}

class _TopicDetailPanelState extends State<TopicDetailPanel> {
  late final _title = TextEditingController(text: widget.topic?.title);
  final _form = GlobalKey<FormState>();
  var _editing = false;

  @override
  void didUpdateWidget(TopicDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic?.id != widget.topic?.id) {
      _editing = false;
      _title.text = widget.topic?.title ?? '';
    } else if (!_editing && oldWidget.topic?.title != widget.topic?.title) {
      _title.text = widget.topic?.title ?? '';
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _save(BuildContext context, BuilderTopic topic) {
    if (widget.busy || !_form.currentState!.validate()) return;
    setState(() => _editing = false);
    unawaited(
      context.read<CourseBuilderCubit>().rename(
        NodeKind.topic,
        topic.id,
        _title.text,
      ),
    );
  }

  void _go(BuildContext context, TopicStep step, String topicId) {
    context.go(switch (step) {
      TopicStep.video => AppRoutes.teacherVideos(widget.courseId, topicId),
      TopicStep.notes => AppRoutes.teacherNotes(widget.courseId, topicId),
      _ => AppRoutes.teacherQuestions,
    });
  }

  Future<void> _publish(BuildContext context, BuilderTopic topic) {
    final cubit = context.read<CourseBuilderCubit>();
    return cubit.publish(
      topic.id,
      confirm: () => confirmPublish(context, widget.code ?? '', topic.title),
    );
  }

  Widget _header(BuildContext context, BuilderTopic topic) {
    final scheme = context.appColors;
    final theme = Theme.of(context);
    final readiness = topic.readiness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s2,
      children: [
        if (_editing)
          Form(
            key: _form,
            child: TextFormField(
              key: ValueKey('title-${topic.id}'),
              controller: _title,
              autofocus: true,
              enabled: !widget.busy,
              maxLength: 120,
              textDirection: TextDirection.ltr,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Rename',
                counterText: '',
                suffixIcon: IconButton(
                  key: ValueKey('save-${topic.id}'),
                  onPressed: widget.busy ? null : () => _save(context, topic),
                  icon: const Icon(AppIcons.correct, semanticLabel: 'Save'),
                ),
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Enter a title.' : null,
              onFieldSubmitted: (_) => _save(context, topic),
            ),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s2,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: AppSpace.s2,
                  children: [
                    Text(
                      widget.code ?? '',
                      style: AppType.count.copyWith(color: scheme.inkTertiary),
                    ),
                    Expanded(
                      child: Text(
                        topic.title,
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('rename-${topic.id}'),
                tooltip: 'Rename ${widget.code}',
                onPressed: widget.busy
                    ? null
                    : () => setState(() {
                        _title.text = topic.title;
                        _editing = true;
                      }),
                icon: const Icon(AppIcons.edit, size: AppSize.iconSmall),
              ),
            ],
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.s2,
          children: [
            BuilderStatus(isPublished: topic.isPublished),
            Text(
              pluralize(topic.subtopicCount, 'subtopic'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.inkTertiary,
              ),
            ),
          ],
        ),
        if (readiness != null)
          Text(
            readinessSummary(readiness),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.inkSecondary,
            ),
          ),
      ],
    );
  }

  Widget _step(
    BuildContext context,
    TopicReadiness readiness,
    TopicStep step,
    String topicId,
  ) {
    final scheme = context.appColors;
    final theme = Theme.of(context);
    final level = readiness.level(step);
    final ready = level == StepLevel.ready;
    final blocks = level == StepLevel.blocksStudents;
    return Padding(
      key: ValueKey('step-${step.name}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s3,
        vertical: AppSpace.s2,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Wide checklists put the action at the row's end; narrow ones
          // stack it under the note, flush with the step name.
          final inline =
              box.maxWidth + AppSpace.s3 * 2 >= AppSize.builderStepInline;
          final action = TextButton(
            key: ValueKey('step-action-${step.name}'),
            onPressed: () => _go(context, step, topicId),
            style: inline
                ? null
                : TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size.square(AppSize.touchTarget),
                    // The minimum size is the touch target; extra tap padding
                    // would centre short labels off the step name.
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    alignment: AlignmentDirectional.centerStart,
                  ),
            child: Text(stepAction(readiness, step)),
          );
          return Row(
            spacing: AppSpace.s3,
            children: [
              Semantics(
                label: stepLevelLabel(step, level),
                child: ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ready
                          ? scheme.correctWash
                          : blocks
                          ? scheme.warningWash
                          : null,
                      border: ready
                          ? null
                          : Border.all(
                              color: blocks ? scheme.warning : scheme.warmLine,
                              width: AppStroke.strong,
                            ),
                    ),
                    child: SizedBox.square(
                      dimension: AppSpace.s6,
                      child: ready
                          ? Icon(
                              AppIcons.stepDone,
                              size: AppSize.iconStatus - AppSpace.s1,
                              color: scheme.correct,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stepName(step),
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      stepNote(readiness, step),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: blocks ? scheme.warning : scheme.inkTertiary,
                      ),
                    ),
                    if (!inline) action,
                  ],
                ),
              ),
              if (inline)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                  child: action,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _warning(BuildContext context, BuilderTopic topic) {
    final scheme = context.appColors;
    final cubit = context.read<CourseBuilderCubit>();
    final readiness = topic.readiness!;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.warm,
          border: Border.all(color: scheme.warmLine),
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s2,
            children: [
              Text(
                publishWarningTitle(readiness),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: scheme.warmInk,
                ),
              ),
              Text(
                publishWarningBody(readiness),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.warmInk,
                ),
              ),
              Wrap(
                spacing: AppSpace.s2,
                runSpacing: AppSpace.s2,
                children: [
                  FilledButton(
                    onPressed: widget.busy
                        ? null
                        : () => unawaited(cubit.publishAnyway(topic.id)),
                    child: const Text('Publish anyway'),
                  ),
                  OutlinedButton(
                    onPressed: cubit.dismissPublishWarning,
                    child: const Text('Keep as draft'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topic = widget.topic;
    final scheme = context.appColors;
    final theme = Theme.of(context);
    final Widget content;
    if (topic == null) {
      content = Text(
        'Pick a topic to see what it still needs.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: scheme.inkSecondary,
        ),
      );
    } else {
      final readiness = topic.readiness;
      final cubit = context.read<CourseBuilderCubit>();
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s4,
        children: [
          _header(context, topic),
          if (readiness != null)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: scheme.line),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Column(
                children: [
                  for (final step in TopicStep.values) ...[
                    if (step != TopicStep.video)
                      Divider(height: AppStroke.thin, color: scheme.line),
                    _step(context, readiness, step, topic.id),
                  ],
                ],
              ),
            ),
          Row(
            spacing: AppSpace.s3,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Free preview', style: theme.textTheme.titleSmall),
                    Text(
                      'Anyone can open this topic before buying.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Free preview ${widget.code}',
                child: Switch(
                  key: ValueKey('preview-${topic.id}'),
                  value: topic.isFreePreview,
                  onChanged: widget.busy
                      ? null
                      : (value) => unawaited(
                          cubit.setFlags(topic.id, isFreePreview: value),
                        ),
                ),
              ),
            ],
          ),
          if (widget.showWarning && readiness != null) _warning(context, topic),
          if (topic.isPublished)
            OutlinedButton(
              key: ValueKey('publish-${topic.id}'),
              onPressed: widget.busy
                  ? null
                  : () => unawaited(_publish(context, topic)),
              child: const Text('Unpublish topic'),
            )
          else
            FilledButton(
              key: ValueKey('publish-${topic.id}'),
              onPressed: widget.busy
                  ? null
                  : () => unawaited(_publish(context, topic)),
              child: const Text('Publish topic'),
            ),
        ],
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.line),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s6),
        child: content,
      ),
    );
  }
}
