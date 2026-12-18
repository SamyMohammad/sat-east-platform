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
import 'package:sat_east_client/features/teacher/course_builder/presentation/widgets/topic_detail_panel.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

/// One topic's readiness panel as its own page, for widths too narrow to
/// show it beside the tree.
class TopicDetailScreen extends StatelessWidget {
  const TopicDetailScreen({
    required this.courseId,
    required this.topicId,
    super.key,
  });
  final String courseId;
  final String topicId;

  @override
  Widget build(BuildContext context) => BlocProvider<CourseBuilderCubit>(
    create: (_) {
      final cubit = getIt<CourseBuilderCubit>();
      unawaited(cubit.load(courseId).then((_) => cubit.selectTopic(topicId)));
      return cubit;
    },
    child: TopicDetailView(courseId: courseId, topicId: topicId),
  );
}

class TopicDetailView extends StatelessWidget {
  const TopicDetailView({
    required this.courseId,
    required this.topicId,
    super.key,
  });
  final String courseId;
  final String topicId;

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        '${AppRoutes.teacher}/courses/${Uri.encodeComponent(courseId)}',
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<CourseBuilderCubit, CourseBuilderState>(
        listener: (context, state) {
          if (state case CourseBuilderLoaded(:final lastError?)) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(content: Text(courseBuilderError(lastError.code))),
              );
          }
        },
        builder: (context, state) => switch (state) {
          CourseBuilderLoading() => const Center(child: AppSkeleton()),
          CourseBuilderFailed(:final error) => ErrorRetry(
            title: courseBuilderError(error.code),
            message: '',
            onRetry: () => unawaited(
              context
                  .read<CourseBuilderCubit>()
                  .load(courseId)
                  .then(
                    (_) => context.mounted
                        ? context.read<CourseBuilderCubit>().selectTopic(
                            topicId,
                          )
                        : null,
                  ),
            ),
          ),
          CourseBuilderLoaded(tree: null) => const EmptyState(
            title: 'No courses yet.',
            message: '',
          ),
          CourseBuilderLoaded() => ListView(
            padding: const EdgeInsets.all(AppSpace.s4),
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('topic-back'),
                  onPressed: () => _back(context),
                  icon: const Icon(AppIcons.back),
                  label: const Text('Back to course'),
                ),
              ),
              if (state.selectedTopic == null)
                const EmptyState(
                  title: 'This topic no longer exists.',
                  message: '',
                )
              else
                TopicDetailPanel(
                  courseId: courseId,
                  topic: state.selectedTopic,
                  code: state.tree!.codeOf(NodeKind.topic, topicId),
                  busy: state.busyId != null,
                  showWarning: state.publishWarningTopicId == topicId,
                ),
            ],
          ),
        },
      );
}
