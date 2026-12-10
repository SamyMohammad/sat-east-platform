import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_state.dart';

class PaymentRequestsCubit extends Cubit<PaymentRequestsState> {
  PaymentRequestsCubit(this._repository) : super(const PaymentRequestsState());

  final SalesRepository _repository;
  int _generation = 0;

  /// First load. A null [status] means "All"; [selectedId] is kept only if
  /// that order is on the loaded page.
  Future<void> load({
    OrderStatus? status = OrderStatus.underReview,
    int page = 1,
    String? selectedId,
  }) => _request(status, page, selectedId, silent: false);

  /// Re-reads the current page without a loading flash and keeps the
  /// selection if the order is still listed (after a decision, say).
  Future<void> refresh() =>
      _request(state.status, state.page, state.selectedId, silent: true);

  /// Reloads after an error, with the loading state.
  Future<void> retry() =>
      _request(state.status, state.page, state.selectedId, silent: false);

  Future<void> setStatus(OrderStatus? status) async {
    if (isClosed || status == state.status) return;
    await _request(status, 1, null, silent: false);
  }

  Future<void> nextPage() async {
    if (isClosed || state.phase != RequestsPhase.loaded) return;
    if (!(state.data?.hasNext ?? false)) return;
    await _request(state.status, state.page + 1, null, silent: false);
  }

  Future<void> previousPage() async {
    if (isClosed || state.phase != RequestsPhase.loaded) return;
    if (!(state.data?.hasPrevious ?? false)) return;
    await _request(state.status, state.page - 1, null, silent: false);
  }

  void select(String? orderId) {
    if (isClosed || orderId == state.selectedId) return;
    emit(
      PaymentRequestsState(
        phase: state.phase,
        status: state.status,
        page: state.page,
        data: state.data,
        error: state.error,
        selectedId: orderId,
      ),
    );
  }

  Future<void> _request(
    OrderStatus? status,
    int page,
    String? selectedId, {
    required bool silent,
  }) async {
    if (isClosed) return;
    final generation = ++_generation;
    if (!silent) {
      emit(
        PaymentRequestsState(
          status: status,
          page: page,
          selectedId: selectedId,
        ),
      );
    }
    final result = await _repository.listRequests(status: status, page: page);
    // A newer request supersedes this one.
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(:final value):
        emit(
          PaymentRequestsState(
            phase: RequestsPhase.loaded,
            status: status,
            page: value.page,
            data: value,
            selectedId: value.byId(selectedId)?.orderId,
          ),
        );
      case Failure(:final error):
        emit(
          PaymentRequestsState(
            phase: RequestsPhase.error,
            status: status,
            page: page,
            error: error,
            selectedId: selectedId,
          ),
        );
    }
  }
}
