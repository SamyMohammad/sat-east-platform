import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_state.dart';

class SalesCountCubit extends Cubit<SalesCountState> {
  SalesCountCubit(this._repository) : super(const SalesCountLoading());

  final SalesRepository _repository;
  int _generation = 0;

  /// First load: shows the loading state until the count arrives.
  Future<void> load() async {
    if (isClosed) return;
    emit(const SalesCountLoading());
    await _fetch();
  }

  /// Re-reads the count without a loading flash; call it after a decision.
  Future<void> refresh() async {
    if (isClosed) return;
    await _fetch();
  }

  Future<void> _fetch() async {
    final generation = ++_generation;
    final result = await _repository.pendingCount();
    // A newer fetch supersedes this one.
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        emit(SalesCountLoaded(value));
      case Failure(:final error):
        emit(SalesCountError(error));
    }
  }
}
