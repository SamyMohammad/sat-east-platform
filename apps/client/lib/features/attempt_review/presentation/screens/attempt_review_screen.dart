import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/attempt_review/presentation/attempt_review_copy.dart';
import 'package:sat_east_client/features/attempt_review/presentation/cubit/attempt_review_cubit.dart';
import 'package:sat_east_client/features/attempt_review/presentation/cubit/attempt_review_state.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_back_fallback.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/review_question_card.dart';
import 'package:sat_east_client/shared/widgets/skill_breakdown.dart';

class AttemptReviewScreen extends StatelessWidget {
  const AttemptReviewScreen({required this.attemptId, super.key});
  final String attemptId;
  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey(attemptId),
    create: (_) {
      final cubit = getIt<AttemptReviewCubit>();
      unawaited(cubit.load(attemptId));
      return cubit;
    },
    child: AttemptReviewView(attemptId: attemptId),
  );
}

class AttemptReviewView extends StatelessWidget {
  const AttemptReviewView({required this.attemptId, super.key});
  final String attemptId;
  @override
  Widget build(BuildContext context) {
    final gutters = pageGutters(context, horizontalOnly: true);
    Widget readingColumn(Widget child) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.readingColumn),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
          child: child,
        ),
      ),
    );
    return SafeArea(
      child: BlocBuilder<AttemptReviewCubit, AttemptReviewState>(
        builder: (context, state) => switch (state) {
          AttemptReviewLoading() => const ShellBackFallback(
            child: AppSkeleton(),
          ),
          AttemptReviewFailed(:final error) => ShellBackFallback(
            child: SingleChildScrollView(
              primary: true,
              padding:
                  gutters + const EdgeInsets.symmetric(vertical: AppSpace.s4),
              child: readingColumn(
                ErrorRetry(
                  title: AttemptReviewCopy.title,
                  message: AttemptReviewCopy.errorBody(error.code),
                  onRetry: () => unawaited(
                    context.read<AttemptReviewCubit>().load(attemptId),
                  ),
                ),
              ),
            ),
          ),
          AttemptReviewLoaded(:final review) => ListView(
            primary: true,
            padding:
                gutters + const EdgeInsets.symmetric(vertical: AppSpace.s4),
            children: [
              readingColumn(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        // Flush with the title below.
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size.square(AppSize.touchTarget),
                          alignment: AlignmentDirectional.centerStart,
                        ),
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go(AppRoutes.courses);
                          }
                        },
                        child: const Text(AttemptReviewCopy.back),
                      ),
                    ),
                    Text(
                      AttemptReviewCopy.title,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      AttemptReviewCopy.score(
                        review.scoreRaw,
                        review.scoreTotal,
                        review.scorePct,
                      ),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontFeatures: AppType.count.fontFeatures,
                      ),
                    ),
                    if (review.regraded case final regraded?) ...[
                      const SizedBox(height: AppSpace.s2),
                      Text(
                        AttemptReviewCopy.regraded(
                          fromRaw: regraded.raw,
                          fromPct: regraded.pct,
                          raw: review.scoreRaw,
                          total: review.scoreTotal,
                          pct: review.scorePct,
                        ),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: AppSpace.s4),
                    if (review.skills.isNotEmpty) ...[
                      SkillBreakdown(skills: review.skills),
                      const SizedBox(height: AppSpace.s4),
                    ],
                    if (!review.keysVisible)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpace.s3),
                        child: Text(AttemptReviewCopy.hidden),
                      ),
                    if (review.questions.isEmpty)
                      const Text(AttemptReviewCopy.empty),
                  ],
                ),
              ),
              for (var i = 0; i < review.questions.length; i++)
                readingColumn(
                  ReviewQuestionCard(
                    question: review.questions[i],
                    label: AttemptReviewCopy.question(i),
                    keysVisible: review.keysVisible,
                  ),
                ),
            ],
          ),
        },
      ),
    );
  }
}
