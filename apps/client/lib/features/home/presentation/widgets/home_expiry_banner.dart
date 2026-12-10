import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';

class HomeExpiryBanner extends StatelessWidget {
  const HomeExpiryBanner({
    required this.courseTitle,
    required this.warning,
    super.key,
    this.accessApp,
  });
  final String courseTitle;
  final ExpiryWarning warning;

  /// Access app: no activation action (null follows [Env.isAccessApp]).
  final bool? accessApp;

  @override
  Widget build(BuildContext context) {
    final isAccessApp = accessApp ?? Env.isAccessApp;
    return AppBanner(
      kind: AppBannerKind.warning,
      message: HomeCopy.expiry(
        courseTitle,
        warning.daysLeft,
        MaterialLocalizations.of(
          context,
        ).formatMediumDate(warning.expiresAt.toLocal()),
      ),
      actionLabel: isAccessApp ? null : HomeCopy.activate,
      onAction: isAccessApp ? null : () => context.go(AppRoutes.activate),
    );
  }
}
