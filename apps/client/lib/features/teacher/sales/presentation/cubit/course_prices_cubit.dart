import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/price_input.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/course_prices_state.dart';

/// Lists the course prices and saves one course at a time (ADM-05).
class CoursePricesCubit extends Cubit<CoursePricesState> {
  CoursePricesCubit(this._repository) : super(const CoursePricesState());

  final SalesRepository _repository;

  Future<void> load() async {
    if (isClosed) return;
    emit(const CoursePricesState());
    final result = await _repository.listPrices();
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        emit(CoursePricesState(phase: PricesPhase.loaded, prices: value));
      case Failure(:final error):
        emit(CoursePricesState(phase: PricesPhase.error, error: error));
    }
  }

  /// [poundsText] is the whole-pound text the teacher typed. It must be
  /// digits only and above zero; the server re-checks.
  Future<void> savePrice(String courseId, String poundsText) async {
    if (isClosed || state.phase != PricesPhase.loaded) return;
    if (state.rowOf(courseId).saving) return;
    final minor = poundsToMinor(poundsText);
    if (minor == null) {
      _setRow(
        courseId,
        const PriceRowState(error: AppError(ErrorCodes.invalidInput)),
      );
      return;
    }
    _setRow(courseId, const PriceRowState(saving: true));
    final result = await _repository.setPrice(courseId, minor);
    if (isClosed) return;
    switch (result) {
      case Success():
        emit(
          state.copyWith(
            prices: [
              for (final price in state.prices)
                price.courseId == courseId ? price.withAmount(minor) : price,
            ],
            rows: _without(courseId),
            savedCount: state.savedCount + 1,
          ),
        );
        await _refreshSilently();
      case Failure(:final error):
        _setRow(courseId, PriceRowState(error: error));
    }
  }

  /// Re-reads the list after a save; a failure keeps the local update.
  Future<void> _refreshSilently() async {
    final result = await _repository.listPrices();
    if (isClosed) return;
    if (result case Success(:final value)) {
      emit(state.copyWith(prices: value));
    }
  }

  void _setRow(String courseId, PriceRowState row) =>
      emit(state.copyWith(rows: {...state.rows, courseId: row}));

  Map<String, PriceRowState> _without(String courseId) => {
    for (final entry in state.rows.entries)
      if (entry.key != courseId) entry.key: entry.value,
  };
}
