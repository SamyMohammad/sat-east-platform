import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';

enum TransferPhase { loading, loaded, error }

final class TransferDetailsState extends Equatable {
  const TransferDetailsState({
    this.phase = TransferPhase.loading,
    this.saved = TransferDetails.empty,
    this.draft = TransferDetails.empty,
    this.saving = false,
    this.error,
    this.saveError,
    this.revision = 0,
    this.savedCount = 0,
  });

  final TransferPhase phase;

  /// What the server holds.
  final TransferDetails saved;

  /// What the form shows.
  final TransferDetails draft;
  final bool saving;

  /// Why loading failed.
  final AppError? error;

  /// Why the last save failed.
  final AppError? saveError;

  /// Grows when the form must be rebuilt from [draft] (load, discard).
  final int revision;

  /// Grows with every successful save; the screen shows a message on change.
  final int savedCount;

  bool get isDirty => draft != saved;
  bool get isValid => draft.isValid;
  bool get canSave =>
      phase == TransferPhase.loaded && isDirty && isValid && !saving;

  TransferDetailsState copyWith({
    TransferPhase? phase,
    TransferDetails? saved,
    TransferDetails? draft,
    bool? saving,
    AppError? error,
    AppError? saveError,
    bool clearSaveError = false,
    int? revision,
    int? savedCount,
  }) => TransferDetailsState(
    phase: phase ?? this.phase,
    saved: saved ?? this.saved,
    draft: draft ?? this.draft,
    saving: saving ?? this.saving,
    error: error ?? this.error,
    saveError: clearSaveError ? null : saveError ?? this.saveError,
    revision: revision ?? this.revision,
    savedCount: savedCount ?? this.savedCount,
  );

  @override
  List<Object?> get props => [
    phase,
    saved,
    draft,
    saving,
    error,
    saveError,
    revision,
    savedCount,
  ];
}
