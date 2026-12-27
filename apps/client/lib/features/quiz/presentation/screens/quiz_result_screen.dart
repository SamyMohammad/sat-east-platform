// Feature-local imports follow the project convention.
// ignore_for_file: always_use_package_imports

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/attempts/skill_focus.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_reading_scroll.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/skill_breakdown.dart';

import '../../domain/entities/quiz.dart';
import '../quiz_copy.dart';
import '../widgets/quiz_pass_band.dart';
import '../widgets/quiz_result_score.dart';
import '../widgets/quiz_skill_tip.dart';

class QuizResultScreen extends StatelessWidget {
  const QuizResultScreen({
    required this.topicId,
    required this.report,
    super.key,
    this.topicTitle,
    this.accessApp,
  });

  final String topicId;
  final QuizReport report;

  /// The quiz session title (server-numbered, e.g. "2.3 Systems of linear
  /// equations"), named in the pass heading. Null falls back to a generic
  /// heading.
  final String? topicTitle;

  /// Access app: no activation prompt (null follows `Env.isAccessApp`).
  final bool? accessApp;

  @override
  Widget build(BuildContext context) {
    if (!report.passed) {
      return SafeArea(
        child: ShellReadingScroll(
          maxWidth: 560,
          horizontalOnly: false,
          alignment: Alignment.center,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s6,
            children: [
              if (MediaQuery.sizeOf(context).height >= AppSize.shortWindow)
                const AppIllustration(AppIllustrationName.quizRetry),
              _ResultBody(
                topicId: topicId,
                report: report,
                topicTitle: topicTitle,
                accessApp: accessApp,
              ),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      child: SingleChildScrollView(
        primary: true,
        padding: pageGutters(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QuizPassBand(
              report: report,
              topicTitle: topicTitle,
              accessApp: accessApp,
            ),
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSize.readingColumn,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s4),
                  child: _ResultBody(
                    topicId: topicId,
                    report: report,
                    topicTitle: topicTitle,
                    accessApp: accessApp,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Score and the actions under it, then the retake line (fail), the skills
/// and the tip (pass).
class _ResultBody extends StatelessWidget {
  const _ResultBody({
    required this.topicId,
    required this.report,
    required this.topicTitle,
    required this.accessApp,
  });

  final String topicId;
  final QuizReport report;
  final String? topicTitle;
  final bool? accessApp;

  @override
  Widget build(BuildContext context) {
    final retakeAt = report.retakeAt;
    final weakest = report.passed ? weakestSkill(report.skills) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s6,
      children: [
        QuizResultScore(report: report),
        _ResultActions(
          topicId: topicId,
          report: report,
          topicTitle: topicTitle,
          accessApp: accessApp,
        ),
        if (!report.passed)
          Text(
            retakeAt == null
                ? QuizCopy.retakeUnavailable
                : QuizCopy.retake(_localTime(context, retakeAt)),
          ),
        if (_noAccess(accessApp, report)) const Text(LearningCopy.notAvailable),
        if (report.skills.isNotEmpty) ...[
          const Divider(),
          SkillBreakdown(skills: report.skills, passMark: report.passMark),
        ],
        // Practice is per topic; there is no skill-only practice to open.
        if (weakest != null)
          QuizSkillTip(
            skillName: weakest.name,
            onPractise: () => context.go(
              AppRoutes.practice(topicId),
              extra: topicTitle,
            ),
          ),
      ],
    );
  }
}

class _ResultActions extends StatelessWidget {
  const _ResultActions({
    required this.topicId,
    required this.report,
    required this.topicTitle,
    required this.accessApp,
  });

  final String topicId;
  final QuizReport report;
  final String? topicTitle;
  final bool? accessApp;

  @override
  Widget build(BuildContext context) {
    final next = report.nextTopic;
    final noAccessApp = accessApp ?? Env.isAccessApp;
    final noAccess = report.nextNeedsAccess && noAccessApp;
    final needsActivation = report.nextNeedsAccess && !noAccessApp;
    final compact =
        AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
        AppLayout.compact;
    // After a fail, reviewing the answers is the next step.
    final buttons = [
      LoadingButton(
        expanded: compact,
        variant: report.passed
            ? AppButtonVariant.primary
            : AppButtonVariant.secondary,
        label: needsActivation
            ? QuizCopy.enterActivationCode
            : noAccess
            ? QuizCopy.backToCourse
            : report.passed
            ? next == null
                  ? QuizCopy.backToCourse
                  : QuizCopy.nextTopic
            : LearningCopy.backToTopic,
        onPressed: () => context.go(
          needsActivation
              ? AppRoutes.activate
              : noAccess
              ? AppRoutes.courses
              : report.passed
              ? next == null
                    ? AppRoutes.courses
                    : AppRoutes.topic(next.id)
              : AppRoutes.topic(topicId),
        ),
      ),
      LoadingButton(
        expanded: compact,
        variant: report.passed
            ? AppButtonVariant.secondary
            : AppButtonVariant.primary,
        label: QuizCopy.reviewAnswers,
        onPressed: () => context.push<void>(
          AppRoutes.attemptReview(report.attemptId),
          extra: topicTitle,
        ),
      ),
    ];
    final ordered = report.passed ? buttons : buttons.reversed.toList();
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s3,
        children: ordered,
      );
    }
    return Wrap(
      spacing: AppSpace.s3,
      runSpacing: AppSpace.s3,
      children: ordered,
    );
  }
}

/// True when an access-app student passed but the next topic needs access.
bool _noAccess(bool? accessApp, QuizReport report) =>
    report.nextNeedsAccess && (accessApp ?? Env.isAccessApp);

String _localTime(BuildContext context, DateTime instant) {
  final local = instant.toLocal();
  final l10n = MaterialLocalizations.of(context);
  final time = l10n.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '${l10n.formatMediumDate(local)} $time';
}
