import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';

/// The pending-request badge on the Sales entry.
sealed class SalesCountState extends Equatable {
  const SalesCountState();

  @override
  List<Object?> get props => [];
}

final class SalesCountLoading extends SalesCountState {
  const SalesCountLoading();
}

final class SalesCountLoaded extends SalesCountState {
  const SalesCountLoaded(this.count);

  final int count;

  @override
  List<Object?> get props => [count];
}

/// The badge hides; there is nothing to retry on a badge.
final class SalesCountError extends SalesCountState {
  const SalesCountError(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
