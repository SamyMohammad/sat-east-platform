import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sat_east_client/core/router/student_page.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';
import 'package:sat_east_client/shared/widgets/protected_content.dart';
import 'package:sat_east_client/shared/widgets/question_view/answer_state.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/exam_bar.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/feedback_dock.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/homework_navigator.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/practice_question_layout.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_body.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_footer.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_header.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_navigator.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_shortcuts.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/question_shortcuts_help.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/save_status_label.dart';
import 'package:sat_east_client/shared/widgets/question_view/parts/submit_dialog.dart';
import 'package:sat_east_client/shared/widgets/question_view/practice_feedback.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_data.dart';
import 'package:sat_east_client/shared/widgets/question_view/question_view_mode.dart';

/// The one question screen for practice, homework, quiz and mock. Pure
/// presentation: every decision is made by the caller's Cubit.
class QuestionView extends StatelessWidget {
  const QuestionView({
    required this.title,
    required this.question,
    required this.mode,
    required this.answer,
    super.key,
    this.onBack,
    this.onReport,
    this.onSelect,
    this.onEliminate,
    this.onRestore,
    this.onSprChanged,
    this.onCheck,
    this.onNext,
    this.onPrev,
    this.onMark,
    this.onJumpTo,
    this.onSubmit,
    this.onRetrySave,
    this.onToggleTimer,
    this.figureBuilder,
    this.showNavigation = true,
    this.submitLabel = 'Submit quiz',
    this.onReview,
    this.examBarTrailing,
    this.leaveLabel,
    this.locked = false,
    this.sidePanel,
  });

  final bool showNavigation;

  /// Quiz-mode label of the final submit action ("Submit module" for a mock).
  final String submitLabel;

  /// When set, quiz mode opens the caller's own review page instead of the
  /// built-in navigator and submit dialog (the mock exam).
  final VoidCallback? onReview;

  /// Quiz mode: when set, the exam bar shows a leave control with this label
  /// that calls [onBack].
  final String? leaveLabel;

  /// Blocks the question and footer while a submit runs. The header, with
  /// its leave control, stays usable.
  final bool locked;

  /// Quiz mode: an extra action at the end of the exam bar.
  final Widget? examBarTrailing;

  /// Quiz mode: a panel beside the question, under the exam bar. It sits
  /// inside the keyboard shortcuts, so they keep working while it has focus.
  final Widget? sidePanel;
  final String title;
  final QuestionData question;
  final QuestionViewMode mode;
  final AnswerState answer;
  final VoidCallback? onBack;
  final VoidCallback? onReport;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onEliminate;
  final ValueChanged<String>? onRestore;
  final ValueChanged<String>? onSprChanged;
  final VoidCallback? onCheck;
  final VoidCallback? onNext;
  final VoidCallback? onPrev;
  final VoidCallback? onMark;
  final ValueChanged<int>? onJumpTo;
  final VoidCallback? onSubmit;
  final VoidCallback? onRetrySave;

  /// Hide / Show timer (quiz, wide layouts only).
  final VoidCallback? onToggleTimer;
  final Widget Function(BuildContext, String path)? figureBuilder;

  VoidCallback? get _checkAction {
    final current = mode;
    return current is PracticeMode &&
            current.choicesInteractive &&
            answer.hasAnswer &&
            !_repeatsMiss(current.feedback)
        ? onCheck
        : null;
  }

  @override
  Widget build(BuildContext context) {
    return ProtectedContent(
      watermark: true,
      examClockRunning: mode is QuizMode && !mode.isTimeUp,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gutters = StudentPage.isInScope(context)
              ? pageGutters(context, horizontalOnly: true)
              : EdgeInsets.zero;
          final layout = AppLayout.forWidth(
            constraints.maxWidth - gutters.horizontal,
          );
          final labels = switch (question.kind) {
            McqKind(:final choices) => [for (final c in choices) c.label],
            SprKind() => const <String>[],
          };
          final next = mode.forwardAction(onNext);
          final prev = mode.backAction(onPrev);
          final mark = mode.markAction(onMark);
          final primary = showNavigation ? _checkAction ?? next : null;
          final keyboardUi =
              showNavigation && QuestionShortcuts.supportsKeyboardUi(context);
          final help = keyboardUi
              ? QuestionShortcutsHelp.forActions(
                  choiceCount: labels.length,
                  canSelect: onSelect != null,
                  canEliminate: onEliminate != null,
                  canMark: onMark != null,
                  canGoBack: onPrev != null,
                  canGoNext: onNext != null,
                  typedAnswer: question.kind is SprKind,
                  primaryLabel: switch (mode) {
                    PracticeMode() when onCheck != null =>
                      onNext != null ? 'Check, then Next' : 'Check',
                    _ when onNext != null => 'Next',
                    _ => null,
                  },
                )
              : null;
          final body = _animatedBody(
            context,
            layout,
            gutters,
            autofocusSpr: keyboardUi,
            onSprSubmitted: primary == null
                ? null
                : () {
                    // The web text input action can echo a hardware Enter.
                    final keyboard = HardwareKeyboard.instance;
                    if (keyboard.isLogicalKeyPressed(
                          LogicalKeyboardKey.enter,
                        ) ||
                        keyboard.isLogicalKeyPressed(
                          LogicalKeyboardKey.numpadEnter,
                        )) {
                      return;
                    }
                    if (context.mounted &&
                        QuestionShortcuts.acceptsInput(context)) {
                      primary();
                    }
                  },
          );
          Widget fixed(Widget child) => Padding(padding: gutters, child: child);
          return QuestionShortcuts(
            labels: labels,
            choicesInteractive: mode.choicesInteractive,
            onSelect: onSelect,
            onEliminate: onEliminate,
            onMark: mark,
            onPrev: prev,
            onNext: next,
            onPrimary: primary,
            child: Column(
              children: [
                if (showNavigation)
                  // The quiz's exam bar spans the window, as in the mock exam.
                  mode is QuizMode
                      ? _header(context, layout, help)
                      : fixed(_header(context, layout, help)),
                if (mode is PracticeMode && showNavigation)
                  Expanded(
                    child: PracticeQuestionLayout(
                      questionId: question.id,
                      body: body,
                      dock: (revealFeedback) =>
                          fixed(_footer(context, layout, revealFeedback)),
                    ),
                  )
                else ...[
                  Expanded(
                    // Always a row in a quiz, so opening the panel does not
                    // remount the question.
                    child: mode is QuizMode
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: AbsorbPointer(
                                  absorbing: locked,
                                  child: body,
                                ),
                              ),
                              ?sidePanel,
                            ],
                          )
                        : body,
                  ),
                  if (showNavigation)
                    AbsorbPointer(
                      absorbing: locked,
                      child: fixed(_footer(context, layout)),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _animatedBody(
    BuildContext context,
    AppLayout layout,
    EdgeInsets gutters, {
    required bool autofocusSpr,
    required VoidCallback? onSprSubmitted,
  }) => _QuestionBodyTransition(
    questionId: question.id,
    duration: AppMotion.resolve(context, AppMotion.enter),
    child: KeyedSubtree(
      key: ValueKey(question.id),
      child: _bodyWithPanel(layout, gutters, autofocusSpr, onSprSubmitted),
    ),
  );

  Widget _bodyWithPanel(
    AppLayout layout,
    EdgeInsets gutters,
    bool autofocusSpr,
    VoidCallback? onSprSubmitted,
  ) {
    final hasPanel = mode is HomeworkMode && layout != AppLayout.compact;
    final body = _withReport(
      QuestionBody(
        question: question,
        mode: mode,
        answer: answer,
        layout: layout,
        onSelect: onSelect,
        onEliminate: onEliminate,
        onRestore: onRestore,
        onSprChanged: onSprChanged,
        onSprSubmitted: onSprSubmitted,
        autofocusSpr: autofocusSpr && onSprChanged != null,
        dockOverlapsBody: onReport == null,
        onMark: onMark,
        figureBuilder: figureBuilder,
        showInlineFeedback: !showNavigation,
        gutters: hasPanel ? EdgeInsets.only(left: gutters.left) : gutters,
      ),
      layout,
      gutters,
    );
    if (mode case HomeworkMode(
      :final title,
      :final index,
      :final total,
      :final answered,
      :final marked,
    ) when layout != AppLayout.compact) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: body),
          Padding(
            padding: EdgeInsets.only(right: gutters.right),
            child: HomeworkNavigatorPanel(
              title: title,
              total: total,
              index: index,
              answered: answered,
              marked: marked,
              onJumpTo: onJumpTo,
              onSubmit: onSubmit,
            ),
          ),
        ],
      );
    }
    return body;
  }

  Widget _withReport(Widget body, AppLayout layout, EdgeInsets gutters) {
    final report = onReport;
    if (report == null) return body;
    return Builder(
      builder: (context) => Column(
        children: [
          Expanded(child: body),
          Padding(
            padding:
                gutters +
                EdgeInsets.fromLTRB(
                  layout == AppLayout.compact ? AppSpace.s4 : AppSpace.s8,
                  0,
                  layout == AppLayout.compact ? AppSpace.s4 : AppSpace.s8,
                  PracticeQuestionLayout.bottomInsetOf(context),
                ),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSize.questionColumn,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: report,
                    child: const Text('Report a problem'),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, AppLayout layout, Widget? help) =>
      switch (mode) {
        PracticeMode(
          :final rep,
          :final repTarget,
          :final outcomes,
          :final progressLabel,
          :final modeLabel,
        ) =>
          QuestionHeader(
            title: title,
            modeLabel: modeLabel,
            practice: true,
            progressLabel: progressLabel ?? 'Rep $rep of $repTarget',
            done: rep - 1,
            total: repTarget,
            current: rep - 1,
            outcomes: outcomes,
            onBack: onBack,
            trailing: help,
          ),
        HomeworkMode(
          :final index,
          :final total,
          :final answered,
          :final saveStatus,
        ) =>
          QuestionHeader(
            title: title,
            modeLabel: 'Homework · $total questions',
            progressLabel: '${answered.length} of $total answered',
            done: answered.length,
            total: total,
            current: index,
            onBack: onBack,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SaveStatusLabel(status: saveStatus, onRetry: onRetrySave),
                ?help,
              ],
            ),
          ),
        final QuizMode quiz => Column(
          children: [
            ExamBar(
              title: title,
              shortTitle: quiz.title,
              subtitle: '${quiz.total} questions',
              remaining: quiz.remaining,
              timeBudget: quiz.timeBudget,
              warning: quiz.isWarning,
              timerHidden: quiz.timerHidden,
              compact: layout == AppLayout.compact,
              onToggleTimer: onToggleTimer,
              trailing: examBarTrailing,
              shortcutsHelp: help,
              leaveLabel: leaveLabel,
              onLeave: onBack,
            ),
            if (quiz.showsWarningBanner)
              ExamWarningBanner(
                warnAt: quiz.warnAt,
                onReviewMarked: locked || quiz.marked.isEmpty
                    ? null
                    : () => _openNavigator(context, layout, quiz),
              ),
          ],
        ),
      };

  Widget _footer(
    BuildContext context,
    AppLayout layout, [
    VoidCallback? revealFeedback,
  ]) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final leading = onPrev == null
        ? null
        : LoadingButton(
            label: 'Back',
            expanded: layout == AppLayout.compact,
            onPressed: mode.backAction(onPrev),
            variant: AppButtonVariant.secondary,
          );
    Widget middle(String text) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: style,
    );

    switch (mode) {
      case PracticeMode(
        :final feedback,
        :final noteAuthor,
      ):
        final done = feedback is Correct || feedback is Revealed;
        final checkEnabled = _checkAction != null;
        final blockedByMiss = feedback is FirstMiss && !checkEnabled;
        return FeedbackDock(
          key: ValueKey('dock-${question.id}'),
          feedback: feedback,
          author: noteAuthor,
          onCheck: _checkAction,
          actions: [
            ?leading,
            if (revealFeedback != null)
              TextButton(
                onPressed: revealFeedback,
                child: Text(done ? 'See worked example' : 'See hint'),
              ),
            if (blockedByMiss && layout != AppLayout.compact)
              Text(
                question.kind is SprKind
                    ? 'Type another answer'
                    : 'Pick another answer',
                textAlign: TextAlign.end,
                style: style,
              ),
            if (done)
              LoadingButton(
                label: 'Next',
                expanded: layout == AppLayout.compact,
                minWidth: layout == AppLayout.compact
                    ? null
                    : AppSize.dockPrimaryMinWidth,
                onPressed: mode.forwardAction(onNext),
              ),
          ],
        );
      case HomeworkMode(
        :final title,
        :final index,
        :final total,
        :final answered,
        :final marked,
      ):
        final label = 'Question ${index + 1} of $total';
        return QuestionFooter(
          leading: LoadingButton(
            label: 'Back',
            onPressed: mode.backAction(onPrev),
            variant: AppButtonVariant.secondary,
          ),
          middle: layout == AppLayout.compact
              ? _NavigatorFooterButton(
                  label: label,
                  onPressed: () => showHomeworkNavigatorSheet(
                    context,
                    title: title,
                    total: total,
                    index: index,
                    answered: answered,
                    marked: marked,
                    onJumpTo: onJumpTo,
                    onSubmit: onSubmit,
                  ),
                )
              : middle(label),
          primary: LoadingButton(
            label: 'Next',
            onPressed: mode.forwardAction(onNext),
          ),
        );
      case final QuizMode quiz:
        return _quizFooter(context, layout, quiz);
    }
  }

  Widget _quizFooter(
    BuildContext context,
    AppLayout layout,
    QuizMode quiz,
  ) {
    final index = quiz.index;
    final total = quiz.total;
    final compact = layout == AppLayout.compact;
    final label = 'Question ${index + 1} of $total';
    final back = LoadingButton(
      label: 'Back',
      onPressed: quiz.backAction(onPrev),
      variant: AppButtonVariant.secondary,
    );
    final primary = index == total - 1
        ? LoadingButton(
            label: submitLabel,
            onPressed: onReview != null
                ? (quiz.isTimeUp ? null : onReview)
                : _confirmSubmit(context, quiz),
          )
        : LoadingButton(label: 'Next', onPressed: quiz.forwardAction(onNext));
    void open() => _openNavigator(context, layout, quiz);

    if (layout != AppLayout.expanded) {
      // Phone and medium widths: Back on the left, primary on the right.
      return QuestionFooter(
        phoneComposition: true,
        leading: back,
        middle: compact
            ? _NavigatorFooterButton(label: label, onPressed: open)
            : _inkNavigatorButton(context, label, open),
        primary: primary,
      );
    }
    return QuestionFooter(
      leading: null,
      middle: _inkNavigatorButton(context, label, open),
      primary: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpace.s3,
        children: [back, primary],
      ),
    );
  }

  Widget _inkNavigatorButton(
    BuildContext context,
    String label,
    VoidCallback onPressed,
  ) {
    final colors = context.appColors;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colors.raised,
        foregroundColor: colors.ink,
        side: BorderSide(color: colors.lineStrong),
        minimumSize: const Size(0, AppSize.touchTarget),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpace.s1,
        children: [
          Flexible(child: Text(label, textAlign: TextAlign.center)),
          const Icon(AppIcons.collapse, size: AppSize.iconStatus),
        ],
      ),
    );
  }

  /// Opens the phone sheet or the wide popover for a quiz. Cells jump only
  /// until time is up.
  void _openNavigator(
    BuildContext context,
    AppLayout layout,
    QuizMode quiz,
  ) {
    final review = onReview;
    if (review != null) {
      review();
      return;
    }
    final open = layout == AppLayout.compact
        ? showNavigatorSheet
        : showNavigatorPopover;
    unawaited(
      open(
        context,
        title: '${quiz.title} questions',
        total: quiz.total,
        index: quiz.index,
        answered: quiz.answered,
        marked: quiz.marked,
        onJumpTo: quiz.isTimeUp ? null : onJumpTo,
        submitLabel: submitLabel,
        onSubmitPressed: _confirmSubmit(context, quiz),
      ),
    );
  }

  /// Null when submitting is disabled; otherwise opens the confirm dialog.
  VoidCallback? _confirmSubmit(BuildContext context, QuizMode quiz) {
    final onConfirm = quiz.submitAction(onSubmit);
    if (onConfirm == null) return null;
    return () => unawaited(
      showSubmitConfirmDialog(
        context,
        title: '$submitLabel?',
        body: 'After you submit, your answers are locked and marked.',
        confirmLabel: submitLabel,
        total: quiz.total,
        answered: quiz.answered,
        onSubmit: onConfirm,
        onJumpTo: onJumpTo,
      ),
    );
  }

  /// Under `FirstMiss` the same answer cannot be checked twice.
  bool _repeatsMiss(PracticeFeedback feedback) {
    if (feedback is! FirstMiss) return false;
    return switch (question.kind) {
      McqKind() => answer.selected == feedback.missed,
      SprKind() => answer.sprText == feedback.missed,
    };
  }
}

/// Phone footer centre button: "Question i of n" and an up chevron. Wraps
/// rather than ellipsizing: the copy is never cut.
class _NavigatorFooterButton extends StatelessWidget {
  const _NavigatorFooterButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, AppSize.touchTarget),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpace.s1,
        children: [
          Flexible(child: Text(label, textAlign: TextAlign.center)),
          const Icon(AppIcons.collapse, size: AppSize.iconStatus),
        ],
      ),
    );
  }
}

/// Keeps only the current question mounted while its body animates in.
class _QuestionBodyTransition extends StatefulWidget {
  const _QuestionBodyTransition({
    required this.questionId,
    required this.duration,
    required this.child,
  });

  final String questionId;
  final Duration duration;
  final Widget child;

  @override
  State<_QuestionBodyTransition> createState() =>
      _QuestionBodyTransitionState();
}

class _QuestionBodyTransitionState extends State<_QuestionBodyTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
  );
  late final Animation<double> _opacity = _controller.drive(
    CurveTween(curve: AppMotion.emphasized),
  );
  late final Animation<Offset> _offset = _opacity.drive(
    Tween(begin: const Offset(0.06, 0), end: Offset.zero),
  );

  @override
  void didUpdateWidget(_QuestionBodyTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    if (widget.duration == Duration.zero) {
      _controller.value = 1;
    } else if (oldWidget.questionId != widget.questionId) {
      unawaited(_controller.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    child: SlideTransition(position: _offset, child: widget.child),
  );
}
