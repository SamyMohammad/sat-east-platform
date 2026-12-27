import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/free_topic_cubit.dart';
import 'package:sat_east_client/shared/widgets/access_card.dart';

/// The access app's no-course or expired state, the same on Home, Courses,
/// Skills and Mock exams.
class AccessNotice extends StatelessWidget {
  const AccessNotice({
    required this.expired,
    required this.onCheckAgain,
    super.key,
  });

  final bool expired;
  final VoidCallback onCheckAgain;

  @override
  Widget build(BuildContext context) {
    if (expired) {
      return AccessCard(
        icon: AppIcons.locked,
        title: LearningCopy.expiredTitle,
        message: LearningCopy.expiredBody,
        onCheckAgain: onCheckAgain,
      );
    }
    final email = context.select<AuthCubit, String?>(
      (cubit) => switch (cubit.state) {
        AuthSignedIn(:final user) => user.email,
        _ => null,
      },
    );
    return BlocProvider(
      create: (_) {
        final cubit = getIt<FreeTopicCubit>();
        unawaited(cubit.load());
        return cubit;
      },
      child: BlocBuilder<FreeTopicCubit, String?>(
        builder: (context, slug) => AccessCard(
          icon: AppIcons.courses,
          title: LearningCopy.accessAppNoCourses,
          message: LearningCopy.noCourseBody(email),
          onCheckAgain: onCheckAgain,
          onTryFreeTopic: slug == null
              ? null
              : () => context.go(
                  Uri(
                    path: AppRoutes.courses,
                    queryParameters: {'course': slug},
                  ).toString(),
                ),
          onSignOut: () => unawaited(context.read<AuthCubit>().signOut()),
        ),
      ),
    );
  }
}
