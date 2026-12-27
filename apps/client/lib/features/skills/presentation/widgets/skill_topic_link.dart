import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/focus_ring.dart';

class SkillTopicLink extends StatelessWidget {
  const SkillTopicLink({
    required this.topicId,
    required this.child,
    required this.label,
    super.key,
    this.title,
  });

  final String? topicId;
  final String? title;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final id = topicId;
    final open = id == null
        ? null
        : () => context.go(AppRoutes.topic(id), extra: title);
    return Semantics(
      container: true,
      label: label,
      button: open != null,
      onTap: open,
      excludeSemantics: true,
      child: open == null
          ? child
          : FocusRingScope(
              child: InkWell(
                onTap: open,
                excludeFromSemantics: true,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSize.touchTarget,
                  ),
                  child: Row(
                    spacing: AppSpace.s2,
                    children: [
                      Expanded(child: child),
                      Icon(AppIcons.next, color: context.appColors.inkTertiary),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
