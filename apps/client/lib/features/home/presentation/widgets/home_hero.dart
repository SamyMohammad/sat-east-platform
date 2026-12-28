import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_course_progress.dart';
import 'package:sat_east_client/features/home/presentation/widgets/home_stepper.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/shared/widgets/band_surface.dart';

/// Widest content column of the Home hero and the sections below it.
const double homeMaxWidth = 1120;

typedef HomeStepAction = ({
  String route,
  String line,
  String name,
  String button,
  bool opensTopic,
  IconData icon,
});

HomeStepAction homeStepAction(
  CurrentStep step,
  String topicId, {
  String cooldownTime = '',
}) {
  final opensTopic = switch (step) {
    QuizStep(
      quiz: QuizCooldown() ||
          QuizPracticeNeeded() ||
          QuizHomeworkNeeded() ||
          QuizReviewNeeded(),
    ) =>
      true,
    _ => false,
  };
  final (route, line, name, icon) = switch (step) {
    VideoStep(:final video) => (
      AppRoutes.video(topicId, video.assetId),
      HomeCopy.watchVideo,
      HomeCopy.video,
      AppIcons.video,
    ),
    NotesStep(:final note) => (
      AppRoutes.notes(topicId, note.assetId),
      HomeCopy.readNotes,
      HomeCopy.notes,
      AppIcons.notes,
    ),
    PracticeStep(:final count, :final min) => (
      AppRoutes.practice(topicId),
      HomeCopy.practiceCount(count, min),
      HomeCopy.practice,
      AppIcons.workedExample,
    ),
    HomeworkStep(:final homework) => (
      AppRoutes.homework(topicId),
      switch ((homework.state, homework.total)) {
        (HomeworkState.inProgress, final int total) =>
          HomeCopy.homeworkProgress(homework.answered, total),
        _ => HomeCopy.homeworkStart,
      },
      HomeCopy.homework,
      AppIcons.homework,
    ),
    QuizStep(:final quiz) => (
      opensTopic ? AppRoutes.topic(topicId) : AppRoutes.quiz(topicId),
      switch (quiz) {
        QuizAvailable() => HomeCopy.takeQuiz,
        QuizInProgress() => HomeCopy.finishQuiz,
        QuizCooldown() => HomeCopy.quizCooldown(cooldownTime),
        QuizPracticeNeeded() ||
        QuizHomeworkNeeded() ||
        QuizReviewNeeded() => HomeCopy.openTopic,
      },
      HomeCopy.quiz,
      AppIcons.quiz,
    ),
  };
  return (
    route: route,
    line: line,
    name: name,
    button: opensTopic ? HomeCopy.openTopic : HomeCopy.continueStep(name),
    opensTopic: opensTopic,
    icon: icon,
  );
}

/// The navy hero: greeting, the current topic, its five steps, the meta line
/// and the continue button. [wide] adds the course progress card on the right.
class HomeHero extends StatelessWidget {
  const HomeHero({required this.summary, required this.wide, super.key});
  final HomeReady summary;
  final bool wide;

  @override
  Widget build(BuildContext context) => BandSurface(
    padding: EdgeInsets.fromLTRB(
      wide ? AppSpace.s12 : AppSpace.s4,
      wide ? AppSpace.s12 : AppSpace.s6,
      wide ? AppSpace.s12 : AppSpace.s4,
      wide ? AppSpace.s12 : AppSpace.s6 + AppSpace.s1,
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: homeMaxWidth),
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: AppSpace.s12 + AppSpace.s8,
                children: [
                  Expanded(flex: 11, child: _NextStep(summary: summary)),
                  Expanded(flex: 9, child: HomeCurveCard(summary: summary)),
                ],
              )
            : _NextStep(summary: summary),
      ),
    ),
  );
}

class _NextStep extends StatelessWidget {
  const _NextStep({required this.summary});
  final HomeReady summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    final cooldown = switch (summary.step) {
      QuizStep(quiz: QuizCooldown(:final availableAt)) => _localTime(
        context,
        availableAt,
      ),
      _ => '',
    };
    final action = homeStepAction(
      summary.step,
      summary.topic.topicId,
      cooldownTime: cooldown,
    );
    final meta = HomeCopy.stepMeta(summary.step, cooldownTime: cooldown);
    final compact =
        AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
        AppLayout.compact;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s5,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s2,
            children: [
              Text(
                HomeCopy.greeting(
                  summary.firstName,
                  firstRun: summary.firstRun,
                ),
                style: AppType.section.copyWith(color: colors.bandInk),
              ),
              Semantics(
                header: true,
                child: Text(
                  summary.topic.title,
                  style: AppType.displayHero.copyWith(
                    fontSize: (constraints.maxWidth * .09).clamp(28.0, 44.0),
                    color: colors.bandInk,
                  ),
                ),
              ),
              Text(
                HomeCopy.context(
                  summary.courseTitle,
                  summary.unitTitle,
                  summary.topicSortLabel,
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.bandInk2,
                ),
              ),
            ],
          ),
          if (summary.step.index > 0) HomeStepper(step: summary.step),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: meta.lead,
                  style: TextStyle(
                    color: colors.bandInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(text: meta.rest),
              ],
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.bandInk2,
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _OnBandButton(
              label: summary.firstRun
                  ? HomeCopy.startTopic(summary.topicSortLabel)
                  : action.button,
              expanded: compact,
              onPressed: () => context.go(action.route),
            ),
          ),
        ],
      ),
    );
  }
}

/// The primary action on the band: Baby Blue ground, navy label.
class _OnBandButton extends StatelessWidget {
  const _OnBandButton({
    required this.label,
    required this.expanded,
    required this.onPressed,
  });
  final String label;
  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final button = FilledButton.icon(
      onPressed: onPressed,
      iconAlignment: IconAlignment.end,
      icon: const Icon(AppIcons.forward, size: AppSize.iconSmall),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: colors.bandAccent,
        foregroundColor: colors.band,
        minimumSize: const Size(AppSize.touchTarget, AppSize.touchTarget),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s5,
          vertical: AppSpace.s2,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.control)),
        ),
        elevation: AppRadius.none,
      ),
    );
    return expanded ? SizedBox(width: double.infinity, child: button) : button;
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
