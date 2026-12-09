import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';

sealed class OrdersState extends Equatable {
  const OrdersState();

  @override
  List<Object?> get props => const [];
}

final class OrdersLoading extends OrdersState {
  const OrdersLoading();
}

/// At least one order, newest first.
final class OrdersLoaded extends OrdersState {
  const OrdersLoaded(this.orders);

  final List<Order> orders;

  @override
  List<Object?> get props => [orders];
}

final class OrdersEmpty extends OrdersState {
  const OrdersEmpty();
}

final class OrdersFailed extends OrdersState {
  const OrdersFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
