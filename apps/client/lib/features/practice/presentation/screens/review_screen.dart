import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_cubit.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_state.dart';
import 'package:sat_east_client/features/practice/presentation/review_copy.dart';
import 'package:sat_east_client/features/practice/presentation/widgets/practice_question.dart';
import 'package:sat_east_client/features/practice/presentation/widgets/review_summary.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_back_fallback.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_reading_scroll.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

/// The review the server requires after a failed quiz (LRN-04). Same question
/// flow as practice; every exit goes back to the topic.
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({required this.topicId, super.key, this.title});

  final String topicId;
  final String? title;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey(topicId),
    create: (_) {
      final cubit = getIt<PracticeCubit>();
      unawaited(cubit.startReview(topicId));
      return cubit;
    },
    child: ReviewView(topicId: topicId, title: title),
  );
}

class ReviewView extends StatelessWidget {
  const ReviewView({required this.topicId, super.key, this.title});

  final String topicId;
  final String? title;

  @override
  Widget build(BuildContext context) {
    void back() => context.go(AppRoutes.topic(topicId));
    return SafeArea(
      child: BlocBuilder<PracticeCubit, PracticeState>(
        builder: (context, state) => switch (state) {
          PracticeLoading() => const ShellBackFallback(
            child: ShellReadingScroll(child: AppSkeleton()),
          ),
          PracticeFailed(:final error) => ShellReadingScroll(
            child: _Failed(topicId: topicId, error: error, onBack: back),
          ),
          final PracticeInProgress progress => PracticeQuestionView(
            title: title ?? ReviewCopy.title,
            progress: progress,
            onBack: back,
            modeLabel: ReviewCopy.title,
            progressLabel: ReviewCopy.progressLabel(
              progress.index + 1,
              progress.set.repTarget,
            ),
          ),
          PracticeSummary(:final total) => ShellReadingScroll(
            child: ReviewSummaryView(total: total, onBack: back),
          ),
        },
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({
    required this.topicId,
    required this.error,
    required this.onBack,
  });

  final String topicId;
  final AppError error;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => switch (error.code) {
    ErrorCodes.topicLocked => EmptyState(
      title: ReviewCopy.title,
      message: LearningCopy.lockedBody,
      actionLabel: ReviewCopy.backButton,
      onAction: onBack,
    ),
    ErrorCodes.invalidInput => EmptyState(
      title: ReviewCopy.title,
      message: ReviewCopy.nothingLeft,
      actionLabel: ReviewCopy.backButton,
      onAction: onBack,
    ),
    ErrorCodes.poolExhausted => EmptyState(
      title: ReviewCopy.title,
      message: ReviewCopy.noQuestions,
      actionLabel: ReviewCopy.backButton,
      onAction: onBack,
    ),
    ErrorCodes.notEnrolled => EmptyState(
      title: LearningCopy.notEnrolledTitle,
      message: LearningCopy.notEnrolledBody,
      actionLabel: ReviewCopy.backButton,
      onAction: onBack,
    ),
    ErrorCodes.accessExpired => EmptyState(
      title: LearningCopy.expiredTitle,
      message: LearningCopy.expiredBody,
      actionLabel: ReviewCopy.backButton,
      onAction: onBack,
    ),
    final code => ErrorRetry(
      title: ReviewCopy.errorTitle,
      message: ReviewCopy.errorBody(code),
      onRetry: () =>
          unawaited(context.read<PracticeCubit>().startReview(topicId)),
      secondaryLabel: ReviewCopy.backButton,
      onSecondary: onBack,
    ),
  };
}
