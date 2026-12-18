import 'package:flutter/material.dart';

import 'package:sat_east_client/features/teacher/course_builder/domain/entities/course_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/course_builder_readiness_copy.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';

/// Warns about the first topic that is live to students with a short step.
/// Shows nothing when every published topic is complete.
class BuilderAttentionBanner extends StatelessWidget {
  const BuilderAttentionBanner({
    required this.tree,
    required this.onOpen,
    super.key,
  });
  final CourseTree tree;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final attention = tree.attentionTopics;
    if (attention.isEmpty) return const SizedBox.shrink();
    final first = attention.first;
    final code = tree.codeOf(NodeKind.topic, first.id)!;
    return AppBanner(
      kind: AppBannerKind.warning,
      message: attentionMessage(
        code,
        first.title,
        first.readiness!,
        attention.length - 1,
      ),
      actionLabel: 'Open $code',
      onAction: () => onOpen(first.id),
    );
  }
}
