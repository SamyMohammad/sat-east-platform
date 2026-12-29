import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';

/// Shown while a mock exam's clock is running.
class HomeMockBanner extends StatelessWidget {
  const HomeMockBanner({required this.groupId, super.key});
  final String groupId;

  @override
  Widget build(BuildContext context) => AppBanner(
    kind: AppBannerKind.warning,
    message: HomeCopy.mockRunning,
    actionLabel: HomeCopy.resumeMock,
    onAction: () => context.go(AppRoutes.mockRun(groupId)),
  );
}
