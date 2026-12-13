import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';

enum AssistantsPhase { loading, loaded, error }

enum AssistantOutcomeKind { added, removed, removeFailed }

/// A finished action the screen announces once ([serial] makes each unique).
final class AssistantOutcome extends Equatable {
  const AssistantOutcome(this.kind, this.serial, {this.error});

  final AssistantOutcomeKind kind;
  final int serial;
  final AppError? error;

  @override
  List<Object?> get props => [kind, serial, error];
}

final class AssistantsState extends Equatable {
  const AssistantsState({
    this.phase = AssistantsPhase.loading,
    this.assistants = const [],
    this.error,
    this.adding = false,
    this.removingId,
    this.addError,
    this.outcome,
  });

  final AssistantsPhase phase;
  final List<Assistant> assistants;
  final AppError? error;
  final bool adding;

  /// The `userId` being removed.
  final String? removingId;

  /// Why the last add failed (shown under the email field).
  final AppError? addError;
  final AssistantOutcome? outcome;

  bool get busy => adding || removingId != null;

  AssistantsState copyWith({
    AssistantsPhase? phase,
    List<Assistant>? assistants,
    bool? adding,
    String? removingId,
    bool clearRemoving = false,
    AppError? addError,
    bool clearAddError = false,
    AssistantOutcome? outcome,
  }) => AssistantsState(
    phase: phase ?? this.phase,
    assistants: assistants ?? this.assistants,
    error: error,
    adding: adding ?? this.adding,
    removingId: clearRemoving ? null : removingId ?? this.removingId,
    addError: clearAddError ? null : addError ?? this.addError,
    outcome: outcome ?? this.outcome,
  );

  @override
  List<Object?> get props => [
    phase,
    assistants,
    error,
    adding,
    removingId,
    addError,
    outcome,
  ];
}
