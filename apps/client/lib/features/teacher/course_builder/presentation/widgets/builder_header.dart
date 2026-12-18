import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/course_builder_readiness_copy.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_state.dart';

/// Title, "N topics, M fully ready", the course picker and the staff
/// preview link.
class BuilderHeader extends StatelessWidget {
  const BuilderHeader({
    required this.loaded,
    required this.courseId,
    super.key,
  });
  final CourseBuilderLoaded loaded;
  final String? courseId;

  @override
  Widget build(BuildContext context) {
    final tree = loaded.tree!;
    final current = courseId ?? tree.courseId;
    final slug = _slugOf(loaded, current);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s4,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s1,
          children: [
            Text(
              'Course builder',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(
              subtitleText(tree.topicCount, tree.readyCount),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: context.appColors.inkSecondary,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: AppSpace.s3,
          runSpacing: AppSpace.s3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppSize.dialogWidth),
              child: DropdownButtonFormField<String>(
                key: ValueKey(current),
                initialValue: current,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Course'),
                items: [
                  for (final course in loaded.courses)
                    DropdownMenuItem(
                      value: course.id,
                      child: Text(
                        course.title,
                        textDirection: TextDirection.ltr,
                      ),
                    ),
                ],
                onChanged: loaded.busyId != null
                    ? null
                    : (id) {
                        if (id != null && id != courseId) {
                          context.go(
                            '/teacher/courses/${Uri.encodeComponent(id)}',
                          );
                        }
                      },
              ),
            ),
            if (slug != null)
              OutlinedButton.icon(
                onPressed: () => context.go(
                  Uri(
                    path: AppRoutes.courses,
                    queryParameters: {'course': slug},
                  ).toString(),
                ),
                icon: const Icon(AppIcons.preview),
                label: const Text('Preview as a student'),
              ),
          ],
        ),
      ],
    );
  }
}

/// The selected course's slug, for the staff preview link.
String? _slugOf(CourseBuilderLoaded loaded, String id) {
  for (final course in loaded.courses) {
    if (course.id == id) return course.slug;
  }
  return null;
}
