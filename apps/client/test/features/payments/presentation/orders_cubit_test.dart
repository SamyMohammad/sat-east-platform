import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/data/models/order_model.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/repositories/payments_repository.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_state.dart';

import '../payments_fixtures.dart';

class _Payments extends Mock implements PaymentsRepository {}

void main() {
  late _Payments payments;
  final orders = <Order>[
    orderFromJson(orderJson(id: 'a')),
    orderFromJson(orderJson(id: 'b', status: 'approved')),
  ];
  const failure = Failure<List<Order>>(AppError(ErrorCodes.network));

  setUp(() => payments = _Payments());

  blocTest<OrdersCubit, OrdersState>(
    'PAY-10: load emits loaded orders in the order returned',
    build: () {
      when(
        () => payments.getMyOrders(),
      ).thenAnswer((_) async => Success(orders));
      return OrdersCubit(payments: payments);
    },
    act: (cubit) => cubit.load(),
    expect: () => [OrdersLoaded(orders)],
  );

  blocTest<OrdersCubit, OrdersState>(
    'PAY-10: load emits empty when there are no orders',
    build: () {
      when(
        () => payments.getMyOrders(),
      ).thenAnswer((_) async => const Success(<Order>[]));
      return OrdersCubit(payments: payments);
    },
    act: (cubit) => cubit.load(),
    expect: () => [const OrdersEmpty()],
  );

  blocTest<OrdersCubit, OrdersState>(
    'PAY-10: load emits failed with the error',
    build: () {
      when(() => payments.getMyOrders()).thenAnswer((_) async => failure);
      return OrdersCubit(payments: payments);
    },
    act: (cubit) => cubit.load(),
    expect: () => [const OrdersFailed(AppError(ErrorCodes.network))],
  );

  blocTest<OrdersCubit, OrdersState>(
    'PAY-10: retry after a failure shows loading then the orders',
    build: () {
      var calls = 0;
      when(() => payments.getMyOrders()).thenAnswer(
        (_) async => calls++ == 0 ? failure : Success(orders),
      );
      return OrdersCubit(payments: payments);
    },
    act: (cubit) async {
      await cubit.load();
      await cubit.load();
    },
    expect: () => [
      const OrdersFailed(AppError(ErrorCodes.network)),
      const OrdersLoading(),
      OrdersLoaded(orders),
    ],
  );

  test('PAY-10: closing before the response arrives emits nothing', () async {
    when(
      () => payments.getMyOrders(),
    ).thenAnswer((_) async => Success(orders));
    final cubit = OrdersCubit(payments: payments);
    final future = cubit.load();
    await cubit.close();
    await future;
    expect(cubit.state, const OrdersLoading());
  });
}
