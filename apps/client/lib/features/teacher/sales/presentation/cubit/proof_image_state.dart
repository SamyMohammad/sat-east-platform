import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';

sealed class ProofImageState extends Equatable {
  const ProofImageState();

  @override
  List<Object?> get props => [];
}

final class ProofImageLoading extends ProofImageState {
  const ProofImageLoading();
}

final class ProofImageLoaded extends ProofImageState {
  const ProofImageLoaded(this.bytes);

  final Uint8List bytes;

  @override
  List<Object?> get props => [bytes];
}

/// The object is gone from storage ("Screenshot no longer available").
final class ProofImageMissing extends ProofImageState {
  const ProofImageMissing();
}

final class ProofImageError extends ProofImageState {
  const ProofImageError(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
