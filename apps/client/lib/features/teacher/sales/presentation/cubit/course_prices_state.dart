import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/course_price.dart';

enum PricesPhase { loading, loaded, error }

/// Save progress of one course row.
final class PriceRowState extends Equatable {
  const PriceRowState({this.saving = false, this.error});

  final bool saving;
  final AppError? error;

  @override
  List<Object?> get props => [saving, error];
}

/// The Prices list. [rows] holds only courses that were saved or failed.
final class CoursePricesState extends Equatable {
  const CoursePricesState({
    this.phase = PricesPhase.loading,
    this.prices = const [],
    this.error,
    this.rows = const {},
    this.savedCount = 0,
  });

  final PricesPhase phase;
  final List<CoursePrice> prices;
  final AppError? error;
  final Map<String, PriceRowState> rows;

  /// Grows with every successful save; the screen shows a message on change.
  final int savedCount;

  PriceRowState rowOf(String courseId) =>
      rows[courseId] ?? const PriceRowState();

  CoursePricesState copyWith({
    List<CoursePrice>? prices,
    Map<String, PriceRowState>? rows,
    int? savedCount,
  }) => CoursePricesState(
    phase: phase,
    prices: prices ?? this.prices,
    error: error,
    rows: rows ?? this.rows,
    savedCount: savedCount ?? this.savedCount,
  );

  @override
  List<Object?> get props => [phase, prices, error, rows, savedCount];
}
