import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/repositories/payments_repository.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_state.dart';

/// Loads the student's order history (PAY-10). Also serves as the retry.
class OrdersCubit extends Cubit<OrdersState> {
  OrdersCubit({required this._payments}) : super(const OrdersLoading());

  final PaymentsRepository _payments;

  Future<void> load() async {
    if (isClosed) return;
    if (state is! OrdersLoading) emit(const OrdersLoading());
    final result = await _payments.getMyOrders();
    if (isClosed) return;
    emit(switch (result) {
      Success(:final value) when value.isEmpty => const OrdersEmpty(),
      Success(:final value) => OrdersLoaded(value),
      Failure(:final error) => OrdersFailed(error),
    });
  }
}
