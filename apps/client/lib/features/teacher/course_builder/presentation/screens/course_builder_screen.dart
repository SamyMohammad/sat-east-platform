import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/course_builder_copy.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_state.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_attention_banner.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_filters.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_header.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/builder_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/topic_detail_panel.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/app_overlays.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

class CourseBuilderScreen extends StatelessWidget {
  const CourseBuilderScreen({this.courseId, super.key});
  final String? courseId;
  @override
  Widget build(BuildContext context) => BlocProvider<CourseBuilderCubit>(
    key: ValueKey(courseId),
    create: (_) {
      final cubit = getIt<CourseBuilderCubit>();
      unawaited(cubit.load(courseId));
      return cubit;
    },
    child: CourseBuilderView(courseId: courseId),
  );
}

class CourseBuilderView extends StatelessWidget {
  const CourseBuilderView({this.courseId, super.key});
  final String? courseId;
  @override
  Widget build(BuildContext context) =>
      BlocListener<CourseBuilderCubit, CourseBuilderState>(
        listenWhen: (previous, current) =>
            current is CourseBuilderLoaded &&
            current.pendingUndo != null &&
            (previous is! CourseBuilderLoaded ||
                previous.pendingUndo != current.pendingUndo),
        listener: (context, state) {
          final cubit = context.read<CourseBuilderCubit>();
          showAppSnackBar(
            context: context,
            message: 'Order changed.',
            actionLabel: 'Undo',
            onAction: () => unawaited(cubit.undoReorder()),
          );
        },
        child: _content(context),
      );

  Widget _content(
    BuildContext context,
  ) => BlocConsumer<CourseBuilderCubit, CourseBuilderState>(
    listener: (context, state) {
      if (state case CourseBuilderLoaded(:final tree, :final lastError)) {
        if (courseId == null && tree != null) {
          context.go('/teacher/courses/${Uri.encodeComponent(tree.courseId)}');
        }
        if (lastError != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(content: Text(courseBuilderError(lastError.code))),
            );
        }
      }
    },
    builder: (context, state) => switch (state) {
      CourseBuilderLoading() => const Center(
        child: AppSkeleton(),
      ),
      CourseBuilderFailed(:final error) => ErrorRetry(
        title: courseBuilderError(error.code),
        message: '',
        onRetry: () =>
            unawaited(context.read<CourseBuilderCubit>().load(courseId)),
      ),
      CourseBuilderLoaded(tree: null) => const EmptyState(
        title: 'No courses yet.',
        message: '',
        illustration: AppIllustrationName.builderEmpty,
      ),
      CourseBuilderLoaded() => _BuilderBody(loaded: state, courseId: courseId),
    },
  );
}

class _BuilderBody extends StatelessWidget {
  const _BuilderBody({required this.loaded, required this.courseId});
  final CourseBuilderLoaded loaded;
  final String? courseId;

  Future<void> _open(BuildContext context, String topicId, bool split) async {
    final cubit = context.read<CourseBuilderCubit>();
    if (split) {
      cubit.selectTopic(topicId);
      return;
    }
    final id = courseId ?? loaded.tree!.courseId;
    await context.push(AppRoutes.teacherTopic(id, topicId));
    // The topic page has its own cubit, so refresh this tree on return.
    if (!cubit.isClosed) {
      await cubit.load(courseId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tree = loaded.tree!;
    final id = courseId ?? tree.courseId;
    return LayoutBuilder(
      builder: (context, box) {
        final split = box.maxWidth >= AppLayout.splitPane;
        void open(String topicId) => unawaited(_open(context, topicId, split));
        final top = <Widget>[
          BuilderHeader(loaded: loaded, courseId: courseId),
          BuilderAttentionBanner(tree: tree, onOpen: open),
          BuilderFilters(loaded: loaded),
        ];
        final treeView = BuilderTree(loaded: loaded, onOpenTopic: open);
        final reload = Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: loaded.busyId != null
                ? null
                : () => unawaited(
                    context.read<CourseBuilderCubit>().load(courseId),
                  ),
            icon: const Icon(AppIcons.retry),
            label: const Text('Reload'),
          ),
        );
        final panel = TopicDetailPanel(
          courseId: id,
          topic: loaded.selectedTopic,
          code: loaded.selectedTopicId == null
              ? null
              : tree.codeOf(NodeKind.topic, loaded.selectedTopicId!),
          busy: loaded.busyId != null,
          showWarning: loaded.publishWarningTopicId == loaded.selectedTopicId,
        );
        final progress = loaded.busyId == null
            ? null
            : const LinearProgressIndicator(
                minHeight: AppSize.progressThickness,
              );
        if (!split) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?progress,
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpace.s4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpace.s4,
                    children: [...top, treeView, reload],
                  ),
                ),
              ),
            ],
          );
        }
        // The panel takes what the tree leaves above its comfortable width.
        final available = box.maxWidth - AppSpace.s6 * 2 - AppSpace.s5;
        final panelWidth = (available - AppSize.builderTreeWide).clamp(
          AppSize.builderPanelMin,
          AppSize.builderPanel,
        );
        final tall = box.maxHeight >= AppSize.builderSplitMinHeight;
        final treeColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [treeView, reload],
        );
        final panes = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s5,
          children: [
            Expanded(
              child: tall
                  ? SingleChildScrollView(child: treeColumn)
                  : treeColumn,
            ),
            SizedBox(
              width: panelWidth,
              child: tall ? SingleChildScrollView(child: panel) : panel,
            ),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?progress,
            Expanded(
              child: tall
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpace.s6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpace.s4,
                        children: [
                          ...top,
                          Expanded(child: panes),
                        ],
                      ),
                    )
                  // Short window: one page scroll, tree and panel side by side.
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpace.s6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpace.s4,
                        children: [...top, panes],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
