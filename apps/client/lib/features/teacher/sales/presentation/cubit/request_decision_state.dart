import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';

enum RequestDecision { approve, reject, refund }

sealed class RequestDecisionState extends Equatable {
  const RequestDecisionState();

  @override
  List<Object?> get props => [];
}

final class RequestDecisionIdle extends RequestDecisionState {
  const RequestDecisionIdle();
}

final class RequestDecisionSubmitting extends RequestDecisionState {
  const RequestDecisionSubmitting(this.decision);

  final RequestDecision decision;

  @override
  List<Object?> get props => [decision];
}

final class RequestDecisionSucceeded extends RequestDecisionState {
  const RequestDecisionSucceeded(this.decision);

  final RequestDecision decision;

  @override
  List<Object?> get props => [decision];
}

final class RequestDecisionFailed extends RequestDecisionState {
  const RequestDecisionFailed(this.decision, this.error);

  final RequestDecision decision;
  final AppError error;

  /// Somebody else decided first: the list and badge are stale.
  bool get alreadyDecided => error.code == ErrorCodes.invalidState;

  @override
  List<Object?> get props => [decision, error];
}

extension RequestDecisionStateX on RequestDecisionState {
  /// The list and the pending badge must be re-read.
  bool get needsRefresh => switch (this) {
    RequestDecisionSucceeded() => true,
    RequestDecisionFailed(:final alreadyDecided) => alreadyDecided,
    _ => false,
  };
}
