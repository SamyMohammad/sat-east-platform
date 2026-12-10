import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_state.dart';

import '../sales_fixtures.dart';

void main() {
  late FakeSalesRepository repo;
  late SalesCountCubit cubit;
  setUp(() {
    repo = FakeSalesRepository();
    cubit = SalesCountCubit(repo);
  });
  tearDown(() => cubit.close());

  test('PAY-03: starts loading', () {
    expect(cubit.state, const SalesCountLoading());
  });

  test('PAY-03: load emits loading then the count', () async {
    repo.pendingValue = 4;
    final emitted = expectLater(
      cubit.stream,
      emitsInOrder([const SalesCountLoading(), const SalesCountLoaded(4)]),
    );
    await cubit.load();
    await emitted;
  });

  test('PAY-03: load failure emits an error', () async {
    repo.pendingError = const AppError(ErrorCodes.network);
    await cubit.load();
    expect(cubit.state, const SalesCountError(AppError(ErrorCodes.network)));
  });

  test('ADM-08: refresh updates the count without a loading state', () async {
    repo.pendingValue = 2;
    await cubit.load();
    repo.pendingValue = 1;
    final emitted = expectLater(
      cubit.stream,
      emitsInOrder([const SalesCountLoaded(1)]),
    );
    await cubit.refresh();
    await emitted;
  });

  test('PAY-03: refresh failure replaces the count with an error', () async {
    repo.pendingValue = 2;
    await cubit.load();
    repo.pendingError = const AppError(ErrorCodes.forbidden);
    await cubit.refresh();
    expect(cubit.state, const SalesCountError(AppError(ErrorCodes.forbidden)));
  });

  test('PAY-03: a result arriving after close emits nothing', () async {
    final completer = Completer<Result<int>>();
    repo.pending = completer.future;
    final load = cubit.load();
    await cubit.close();
    completer.complete(const Success(9));
    await load;
    expect(cubit.state, const SalesCountLoading());
  });

  test('PAY-03: load and refresh after close do nothing', () async {
    await cubit.close();
    await cubit.load();
    await cubit.refresh();
    expect(repo.pendingCalls, 0);
  });

  test('PAY-03: a stale result never overwrites a newer one', () async {
    final slow = Completer<Result<int>>();
    repo.pending = slow.future;
    final first = cubit.refresh();
    repo
      ..pending = null
      ..pendingValue = 3;
    await cubit.refresh();
    slow.complete(const Success(99));
    await first;
    expect(cubit.state, const SalesCountLoaded(3));
  });
}
