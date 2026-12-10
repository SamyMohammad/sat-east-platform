import 'dart:async';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';

class FakeSalesRepository implements SalesRepository {
  int pendingValue = 0;
  AppError? pendingError;
  Future<Result<int>>? pending;
  int pendingCalls = 0;

  @override
  Future<Result<int>> pendingCount() async {
    pendingCalls++;
    if (pending case final future?) return future;
    return pendingError == null
        ? Success(pendingValue)
        : Failure(pendingError!);
  }
}

void registerSalesFakes({FakeSalesRepository? repository}) {
  final repo = repository ?? FakeSalesRepository();
  getIt.registerFactory<SalesCountCubit>(() => SalesCountCubit(repo));
}

Future<void> unregisterSalesFakes() async {
  if (getIt.isRegistered<SalesCountCubit>()) {
    await getIt.unregister<SalesCountCubit>();
  }
}
