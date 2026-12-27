import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/attempts/late_answers.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';

sealed class QuizState extends Equatable {
  const QuizState();

  @override
  List<Object?> get props => const [];
}

final class QuizLoading extends QuizState {
  const QuizLoading();
}

final class QuizFailed extends QuizState {
  const QuizFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}

final class QuizRunning extends QuizState {
  const QuizRunning({
    required this.session,
    required this.remaining,
    this.index = 0,
    this.answers = const {},
    this.marked = const {},
    this.eliminated = const {},
    this.timerHidden = false,
    this.saveError,
    this.submitError,
    this.submitting = false,
    this.unsaved = false,
  });

  final QuizSession session;
  final int index;
  final Map<String, String?> answers;
  final Set<String> marked;

  /// Crossed-out choice labels per question id.
  final Map<String, Set<String>> eliminated;
  final Duration remaining;
  final bool timerHidden;
  final AppError? saveError;
  final AppError? submitError;
  final bool submitting;

  /// A change is still waiting for the server (or in flight).
  final bool unsaved;

  QuizRunning copyWith({
    int? index,
    Map<String, String?>? answers,
    Set<String>? marked,
    Map<String, Set<String>>? eliminated,
    Duration? remaining,
    bool? timerHidden,
    AppError? saveError,
    AppError? submitError,
    bool? submitting,
    bool? unsaved,
    bool clearSaveError = false,
    bool clearSubmitError = false,
  }) => QuizRunning(
    session: session,
    index: index ?? this.index,
    answers: answers ?? this.answers,
    marked: marked ?? this.marked,
    eliminated: eliminated ?? this.eliminated,
    remaining: remaining ?? this.remaining,
    timerHidden: timerHidden ?? this.timerHidden,
    saveError: clearSaveError ? null : saveError ?? this.saveError,
    submitError: clearSubmitError ? null : submitError ?? this.submitError,
    submitting: submitting ?? this.submitting,
    unsaved: unsaved ?? this.unsaved,
  );

  @override
  List<Object?> get props => [
    session,
    index,
    answers,
    marked,
    eliminated,
    remaining,
    timerHidden,
    saveError,
    submitError,
    submitting,
    unsaved,
  ];
}

final class QuizSubmitted extends QuizState {
  const QuizSubmitted(this.report, {this.lost = LateAnswers.none});

  final QuizReport report;

  /// Answers the server never accepted before time ran out (MISS-01).
  final LateAnswers lost;

  @override
  List<Object?> get props => [report, lost];
}
