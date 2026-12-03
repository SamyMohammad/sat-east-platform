// Feature-local imports follow the project convention.
// ignore_for_file: always_use_package_imports

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/attempts/skill_focus.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/skill_breakdown.dart';

import '../../domain/entities/quiz.dart';
import '../quiz_copy.dart';
import '../widgets/quiz_pass_band.dart';
import '../widgets/quiz_result_score.dart';
import '../widgets/quiz_skill_tip.dart';
import '../widgets/quiz_status_content.dart';

class QuizResultScreen extends StatelessWidget {
  const QuizResultScreen({
    required this.topicId,
    required this.report,
    super.key,
    this.topicTitle,
  });

  final String topicId;
  final QuizReport report;

  /// Title of the quiz's topic, named in the pass heading. Null falls back to
  /// a generic heading.
  final String? topicTitle;

  @override
  Widget build(BuildContext context) {
    if (!report.passed) {
      return SafeArea(
        child: QuizStatusContent(
          maxWidth: 560,
          alignment: Alignment.center,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s6,
            children: [
              const AppIllustration(AppIllustrationName.quizRetry),
              _ResultBody(topicId: topicId, report: report),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QuizPassBand(report: report, topicTitle: topicTitle),
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSize.readingColumn,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s4),
                  child: _ResultBody(topicId: topicId, report: report),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Score, skills, the tip (pass) or retake line (fail), then the actions.
class _ResultBody extends StatelessWidget {
  const _ResultBody({required this.topicId, required this.report});

  final String topicId;
  final QuizReport report;

  @override
  Widget build(BuildContext context) {
    final retakeAt = report.retakeAt;
    final weakest = report.passed ? weakestSkill(report.skills) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s6,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s6,
          children: [
            QuizResultScore(report: report),
            const Divider(),
          ],
        ),
        if (report.skills.isNotEmpty)
          SkillBreakdown(skills: report.skills, passMark: report.passMark),
        if (weakest != null) QuizSkillTip(skillName: weakest.name),
        if (!report.passed)
          Text(
            retakeAt == null
                ? QuizCopy.retakeUnavailable
                : QuizCopy.retake(_localTime(context, retakeAt)),
          ),
        _ResultActions(topicId: topicId, report: report),
      ],
    );
  }
}

class _ResultActions extends StatelessWidget {
  const _ResultActions({required this.topicId, required this.report});

  final String topicId;
  final QuizReport report;

  @override
  Widget build(BuildContext context) {
    final next = report.nextTopic;
    final compact =
        AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
        AppLayout.compact;
    final buttons = [
      LoadingButton(
        expanded: compact,
        label: report.nextNeedsAccess
            ? QuizCopy.enterActivationCode
            : report.passed
            ? next == null
                  ? QuizCopy.backToCourse
                  : QuizCopy.nextTopic
            : LearningCopy.backToTopic,
        onPressed: () => context.go(
          report.nextNeedsAccess
              ? AppRoutes.activate
              : report.passed
              ? next == null
                    ? AppRoutes.courses
                    : AppRoutes.topic(next.id)
              : AppRoutes.topic(topicId),
        ),
      ),
      LoadingButton(
        expanded: compact,
        variant: AppButtonVariant.secondary,
        label: QuizCopy.reviewAnswers,
        onPressed: () =>
            context.push<void>(AppRoutes.attemptReview(report.attemptId)),
      ),
    ];
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s3,
        children: buttons,
      );
    }
    return Wrap(
      spacing: AppSpace.s3,
      runSpacing: AppSpace.s3,
      children: buttons,
    );
  }
}

String _localTime(BuildContext context, DateTime instant) {
  final local = instant.toLocal();
  final l10n = MaterialLocalizations.of(context);
  final time = l10n.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '${l10n.formatMediumDate(local)} $time';
}
