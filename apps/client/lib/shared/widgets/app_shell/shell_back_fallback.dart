import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/router/shell_chrome.dart';
import 'package:sat_east_client/core/router/student_page.dart';
import 'package:sat_east_client/core/router/student_shortcuts.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/app_shell/app_shell_destination.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_header.dart';

/// Restores the shell back control while the page cannot supply its own.
class ShellBackFallback extends StatelessWidget {
  const ShellBackFallback({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    final path = visibleLeafPath(router);
    if (router == null || path == null) return child;
    final target = backTarget(path);
    if (target == null) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShellHeader(
          layout: AppLayout.forWidth(MediaQuery.sizeOf(context).width),
          destination: AppShellDestination.courses,
          backLabel: target.label,
          onBack: () => navigateBack(
            router,
            target,
            blocked: !StudentPage.acceptsInput(context),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
