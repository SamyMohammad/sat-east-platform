import 'package:equatable/equatable.dart';

/// What a regrade of one question would change, read before the teacher
/// confirms. [version] is the question version the counts were taken at.
final class RegradePreview extends Equatable {
  const RegradePreview({
    required this.version,
    required this.students,
    required this.attempts,
    required this.newPasses,
  });
  final int version;
  final int students;
  final int attempts;
  final int newPasses;
  @override
  List<Object?> get props => [version, students, attempts, newPasses];
}

/// What a regrade changed.
final class RegradeResult extends Equatable {
  const RegradeResult({
    required this.students,
    required this.attempts,
    required this.newPasses,
  });
  final int students;
  final int attempts;
  final int newPasses;
  @override
  List<Object?> get props => [students, attempts, newPasses];
}
