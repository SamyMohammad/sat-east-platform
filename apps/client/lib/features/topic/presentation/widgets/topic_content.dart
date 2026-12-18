import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_hues.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/homework/presentation/homework_copy.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_steps.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/topic/presentation/topic_copy.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_header.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_homework_step.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_lock_line.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_next_step_card.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_notes_step.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_step_tile.dart';
import 'package:sat_east_client/features/topic/presentation/widgets/topic_video_step.dart';
import 'package:sat_east_client/shared/widgets/app_chip.dart';
import 'package:sat_east_client/shared/widgets/app_progress.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The topic page: header, the one next-step card, then the path of steps
/// (video, notes, practice, homework, quiz) with each step's state.
class TopicContent extends StatelessWidget {
  const TopicContent({
    required this.topic,
    required this.onPractice,
    required this.onQuiz,
    super.key,
    this.title,
    this.onNotes,
    this.onVideo,
    this.onHomework,
    this.onReport,
  });

  final TopicDetail topic;
  final String? title;
  final VoidCallback onPractice;
  final VoidCallback onQuiz;
  final ValueChanged<TopicNote>? onNotes;
  final ValueChanged<TopicVideo>? onVideo;
  final VoidCallback? onHomework;
  final ValueChanged<String>? onReport;

  @override
  Widget build(BuildContext context) {
    final steps = topicStepsOf(topic);
    final done = steps.where((s) => s.state == TopicStepState.done).length;
    final next = _nextCard(context, steps);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s6,
      children: [
        TopicHeader(
          sortLabel: topic.sortLabel,
          title: title ?? topic.title,
          done: done,
          total: steps.length,
        ),
        ?next,
        if (topic.staffPreview) const _StaffNote(),
        if (steps.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, step) in steps.indexed)
                    _tile(context, step, last: i == steps.length - 1),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    TopicStepEntry step, {
    required bool last,
  }) {
    final current = step.state == TopicStepState.current;
    final quiz = topic.quiz;
    return switch (step.kind) {
      TopicStepKind.video => TopicStepTile(
        icon: AppIcons.video,
        hue: SubjectHue.blue,
        title: TopicCopy.video,
        state: step.state,
        last: last,
        children: [TopicVideoStep(videos: topic.videos, onOpen: onVideo)],
      ),
      TopicStepKind.notes => TopicStepTile(
        icon: AppIcons.notes,
        hue: SubjectHue.teal,
        title: TopicCopy.notes,
        state: step.state,
        last: last,
        children: [
          TopicNotesStep(
            notes: topic.notes,
            lockedByVideo: topic.notesLockedByVideo,
            onOpen: onNotes,
          ),
        ],
      ),
      TopicStepKind.practice => TopicStepTile(
        icon: AppIcons.workedExample,
        hue: SubjectHue.violet,
        title: TopicCopy.practice,
        state: step.state,
        last: last,
        children: [
          AppProgress(
            label: TopicCopy.practiceProgress(
              topic.practiceCount,
              topic.practiceMin,
            ),
            value: topic.practiceMin == 0
                ? 1
                : topic.practiceCount / topic.practiceMin,
          ),
          if (topic.practiceLockedByVideo)
            const TopicLockLine(TopicCopy.watchVideoFirst)
          else if (topic.practiceLockedByNotes)
            const TopicLockLine(TopicCopy.openNotesFirst)
          else if (!current)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: LoadingButton(
                label: TopicCopy.practice,
                variant: AppButtonVariant.secondary,
                onPressed: onPractice,
              ),
            ),
        ],
      ),
      TopicStepKind.homework => TopicStepTile(
        icon: AppIcons.homework,
        hue: SubjectHue.amber,
        title: TopicCopy.homework,
        state: step.state,
        last: last,
        children: [
          TopicHomeworkStep(
            homework: topic.homework,
            onStart: onHomework,
            onReport: onReport,
            showAction: !current,
          ),
        ],
      ),
      TopicStepKind.quiz => TopicStepTile(
        icon: AppIcons.quiz,
        hue: SubjectHue.rose,
        title: TopicCopy.quiz,
        state: step.state,
        last: last,
        children: [
          if (quiz.bestScorePct != null || quiz.passed)
            Wrap(
              spacing: AppSpace.s3,
              runSpacing: AppSpace.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (quiz.bestScorePct case final score?)
                  Text(TopicCopy.bestScore(score)),
                if (quiz.passed)
                  const AppChip(
                    label: TopicCopy.passed,
                    icon: AppIcons.correct,
                  ),
              ],
            ),
          if (!current) ...[
            if (_quizLockLine(context) case final line?) TopicLockLine(line),
            if (_quizAction() case (final label, final onPressed))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: LoadingButton(
                  label: label,
                  variant: AppButtonVariant.secondary,
                  onPressed: onPressed,
                ),
              ),
          ],
        ],
      ),
    };
  }

  /// The quiz's start or resume action, or null while it is waiting.
  (String, VoidCallback)? _quizAction() => switch (topic.quiz) {
    QuizInProgress() => (TopicCopy.resumeQuiz, onQuiz),
    QuizAvailable() => (TopicCopy.startQuiz, onQuiz),
    QuizPracticeNeeded() ||
    QuizHomeworkNeeded() ||
    QuizReviewNeeded() ||
    QuizCooldown() => null,
  };

  String? _quizLockLine(BuildContext context) => switch (topic.quiz) {
    QuizHomeworkNeeded() => TopicCopy.homeworkNeeded,
    QuizReviewNeeded() => TopicCopy.reviewNeeded,
    QuizPracticeNeeded(:final remaining) => TopicCopy.practiceNeeded(
      remaining,
    ),
    QuizCooldown(:final availableAt) => TopicCopy.cooldown(
      _localTime(context, availableAt),
    ),
    QuizAvailable() || QuizInProgress() => null,
  };

  /// The next-step card for the current step, the complete card once the
  /// quiz is passed, or nothing (a staff preview past the notes).
  Widget? _nextCard(BuildContext context, List<TopicStepEntry> steps) {
    final current = steps
        .where((s) => s.state == TopicStepState.current)
        .firstOrNull;
    if (current == null) {
      if (topic.staffPreview || !topic.quiz.passed) return null;
      return const TopicNextStepCard(
        title: TopicCopy.topicCompleteTitle,
        body: TopicCopy.topicCompleteBody,
        complete: true,
      );
    }
    final step = currentStepOf(topic);
    return switch ((current.kind, step)) {
      (TopicStepKind.video, VideoStep(:final video)) => TopicNextStepCard(
        title: TopicCopy.videoTitle,
        body: TopicCopy.videoBody(
          topic.videos.length,
          topic.videos.fold(0, (sum, v) => sum + v.durationS),
          notesNext: topic.practiceLockedByNotes,
        ),
        actionLabel: video.pct > 0
            ? TopicCopy.resumeVideo
            : TopicCopy.watchVideo,
        actionIcon: AppIcons.play,
        onAction: onVideo == null ? null : () => onVideo!(video),
      ),
      (TopicStepKind.notes, NotesStep(:final note)) => TopicNextStepCard(
        title: TopicCopy.notesTitle,
        body: TopicCopy.notesBody,
        actionLabel: TopicCopy.openNotes,
        onAction: onNotes == null ? null : () => onNotes!(note),
      ),
      (TopicStepKind.practice, _) => TopicNextStepCard(
        title: TopicCopy.practiceTitle(topic.practiceMin - topic.practiceCount),
        body: TopicCopy.practiceBody,
        actionLabel: TopicCopy.practice,
        onAction: onPractice,
      ),
      (TopicStepKind.homework, _) =>
        topic.homework.state == HomeworkState.lockedByPractice
            ? const TopicNextStepCard(
                title: HomeworkCopy.title,
                lockLine: HomeworkCopy.practiceNeeded,
              )
            : TopicNextStepCard(
                title: HomeworkCopy.title,
                actionLabel: homeworkActionLabel(topic.homework),
                onAction: onHomework,
              ),
      (TopicStepKind.quiz, _) => TopicNextStepCard(
        title: TopicCopy.quizTitle,
        body: switch (topic.quiz.bestScorePct) {
          final score? => TopicCopy.bestScore(score),
          null => TopicCopy.quizBody,
        },
        lockLine: _quizLockLine(context),
        actionLabel: _quizAction()?.$1,
        onAction: _quizAction()?.$2,
      ),
      _ => null,
    };
  }
}

/// A teacher's preview: practice, homework and the quiz are student-only.
class _StaffNote extends StatelessWidget {
  const _StaffNote();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.line),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.s3,
          children: [
            Icon(AppIcons.teacher, color: colors.inkSecondary),
            const Expanded(child: Text(TopicCopy.staffOnlyStudents)),
          ],
        ),
      ),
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
