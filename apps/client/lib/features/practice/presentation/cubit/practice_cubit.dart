import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/practice/domain/entities/practice.dart';
import 'package:sat_east_client/features/practice/domain/repositories/practice_repository.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_state.dart';
import 'package:sat_east_client/shared/widgets/question_view/rep_outcome.dart';

class PracticeCubit extends Cubit<PracticeState> {
  PracticeCubit(this._repository, this._now) : super(const PracticeLoading());

  final PracticeRepository _repository;
  final DateTime Function() _now;
  String? _topicId;
  DateTime? _shownAt;
  int _correctFirstTry = 0;
  int _generation = 0;
  bool _review = false;

  Future<void> start(String topicId) => _load(topicId, review: false);

  /// Starts or resumes the review the server requires after a failed quiz.
  Future<void> startReview(String topicId) => _load(topicId, review: true);

  Future<void> _load(String topicId, {required bool review}) async {
    if (isClosed) return;
    final generation = ++_generation;
    _topicId = topicId;
    _review = review;
    _correctFirstTry = 0;
    _shownAt = null;
    emit(const PracticeLoading());
    final result = await (review
        ? _repository.startReview(topicId)
        : _repository.start(topicId));
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        if (value.questions.isEmpty) {
          emit(const PracticeFailed(AppError(ErrorCodes.poolExhausted)));
          return;
        }
        final first = _nextIndex(value, -1);
        if (first == null) {
          emit(
            PracticeSummary(correctFirstTry: 0, total: value.questions.length),
          );
          return;
        }
        _shownAt = _now();
        emit(
          PracticeInProgress(
            set: value,
            index: first,
            outcomes: review ? _earlierOutcomes(value) : const [],
          ),
        );
      case Failure(:final error):
        emit(PracticeFailed(error));
    }
  }

  void select(String label) {
    final current = _answering;
    if (current == null ||
        current.checkError != null ||
        current.set.questions[current.index].kind != PracticeKind.mcq ||
        current.selected == label) {
      return;
    }
    emit(_updated(current, selected: label));
  }

  void sprChanged(String text) {
    final current = _answering;
    if (current == null ||
        current.checkError != null ||
        current.set.questions[current.index].kind != PracticeKind.spr ||
        current.sprText == text) {
      return;
    }
    emit(_updated(current, sprText: text));
  }

  Future<void> check() async {
    final current = _answering;
    final shownAt = _shownAt;
    if (current == null || shownAt == null) return;
    final question = current.set.questions[current.index];
    final answer = switch (question.kind) {
      PracticeKind.mcq => current.selected ?? '',
      PracticeKind.spr => current.sprText.trim(),
    };
    if (answer.trim().isEmpty) return;
    final generation = _generation;
    final checkedAt = _now();
    final elapsed = checkedAt.difference(shownAt).inMilliseconds;
    emit(
      _updated(
        current,
        feedback: const Checking(),
        checkError: current.checkError,
      ),
    );
    final result = await _repository.check(
      attemptId: current.set.attemptId,
      questionId: question.id,
      answer: answer,
      timeMs: elapsed < 0 ? 0 : elapsed,
    );
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Failure(:final error):
        emit(
          switch (error.code) {
            ErrorCodes.notesNeeded ||
            ErrorCodes.topicLocked ||
            ErrorCodes.accessExpired ||
            ErrorCodes.notEnrolled => PracticeFailed(error),
            _ => _updated(current, checkError: error),
          },
        );
        // The server redraws a review whose question was retired.
        if (_review &&
            error.code == ErrorCodes.invalidInput &&
            _topicId != null) {
          await startReview(_topicId!);
        }
      case Success(:final value):
        _shownAt = checkedAt;
        switch (value) {
          case CheckMiss(:final hintMd, :final misconceptionMd):
            final missed = current.firstTry ?? answer;
            emit(
              _updated(
                current,
                feedback: MissedOnce(
                  missed: missed,
                  hintMd: hintMd,
                  misconceptionMd: misconceptionMd,
                ),
                firstTry: missed,
              ),
            );
          case CheckCorrect(:final tryNo):
            if (tryNo == 1) _correctFirstTry++;
            emit(
              _updated(
                current,
                feedback: Done(value),
                outcome: tryNo == 1 ? RepOutcome.firstTry : RepOutcome.missed,
              ),
            );
          case CheckRevealed():
            emit(
              _updated(
                current,
                feedback: Done(value),
                outcome: RepOutcome.missed,
              ),
            );
        }
    }
  }

  void next() {
    final current = state;
    if (isClosed ||
        current is! PracticeInProgress ||
        current.feedback is! Done) {
      return;
    }
    final index = _nextIndex(current.set, current.index);
    if (index == null) {
      emit(
        PracticeSummary(
          correctFirstTry: _correctFirstTry,
          total: current.set.questions.length,
        ),
      );
      return;
    }
    _shownAt = _now();
    emit(
      PracticeInProgress(
        set: current.set,
        index: index,
        outcomes: current.outcomes,
      ),
    );
  }

  Future<Result<void>> report(String questionId, String reason, String? note) {
    final current = state;
    if (isClosed ||
        current is! PracticeInProgress ||
        current.set.questions[current.index].id != questionId) {
      return Future.value(const Failure(AppError(ErrorCodes.invalidInput)));
    }
    return _repository.report(questionId, reason, note);
  }

  /// The first question after [after] that is not already final, if any.
  int? _nextIndex(PracticeSet set, int after) {
    for (var i = after + 1; i < set.questions.length; i++) {
      if (!set.answered.contains(set.questions[i].id)) return i;
    }
    return null;
  }

  /// One slot per question: earlier answers are marked, the rest are open.
  List<RepOutcome?> _earlierOutcomes(PracticeSet set) => [
    for (final question in set.questions)
      set.answered.contains(question.id) ? RepOutcome.answeredEarlier : null,
  ];

  Future<void> practiceMore() {
    final topicId = _topicId;
    return topicId == null ? Future<void>.value() : start(topicId);
  }

  PracticeInProgress? get _answering {
    final current = state;
    if (isClosed || current is! PracticeInProgress) return null;
    return switch (current.feedback) {
      Answering() || MissedOnce() => current,
      Checking() || Done() => null,
    };
  }
}

PracticeInProgress _updated(
  PracticeInProgress current, {
  String? selected,
  String? sprText,
  PracticeStep? feedback,
  String? firstTry,
  AppError? checkError,
  RepOutcome? outcome,
}) => PracticeInProgress(
  set: current.set,
  index: current.index,
  selected: selected ?? current.selected,
  sprText: sprText ?? current.sprText,
  feedback: feedback ?? current.feedback,
  firstTry: firstTry ?? current.firstTry,
  checkError: checkError,
  outcomes: outcome == null ? current.outcomes : _withOutcome(current, outcome),
);

List<RepOutcome?> _withOutcome(PracticeInProgress current, RepOutcome outcome) {
  final outcomes = current.outcomes;
  if (current.index >= outcomes.length) return [...outcomes, outcome];
  if (outcomes[current.index] != null) return outcomes;
  return [...outcomes]..[current.index] = outcome;
}
