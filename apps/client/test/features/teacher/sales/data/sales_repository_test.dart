import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/sales_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/repositories/sales_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/fakes/fake_rpc.dart';

void main() {
  late FakeRpc rpc;
  late SalesRepositoryImpl repo;
  setUp(() {
    rpc = FakeRpc();
    repo = SalesRepositoryImpl(
      SalesRemoteDataSource(rpc.call, (_) async => Uint8List(0)),
    );
  });

  test('PAY-03: pendingCount asks for page 1 of under_review', () async {
    rpc.response = {'total': 7, 'page': 1, 'page_size': 20, 'rows': <Object>[]};
    final result = await repo.pendingCount();
    expect((result as Success<int>).value, 7);
    expect(rpc.calls.single.$1, 'list_payment_requests');
    expect(
      rpc.calls.single.$2,
      equals({'p_status': 'under_review', 'p_page': 1}),
    );
  });

  test('PAY-03: pendingCount reads zero', () async {
    rpc.response = {'total': 0, 'rows': <Object>[]};
    expect((await repo.pendingCount() as Success<int>).value, 0);
  });

  for (final code in [ErrorCodes.forbidden, ErrorCodes.notAuthenticated]) {
    test('PAY-03: pendingCount maps $code', () async {
      rpc.error = PostgrestException(message: code);
      expect((await repo.pendingCount() as Failure<int>).error.code, code);
    });
  }

  test('PAY-03: pendingCount maps network errors', () async {
    rpc.error = const SocketException('offline');
    expect(
      (await repo.pendingCount() as Failure<int>).error.code,
      ErrorCodes.network,
    );
  });

  for (final bad in <Object?>[
    null,
    <Object?>[],
    {'rows': <Object>[]},
    {'total': 'x'},
    {'total': -1},
  ]) {
    test('PAY-03: pendingCount rejects payload $bad', () async {
      rpc.response = bad;
      expect(
        (await repo.pendingCount() as Failure<int>).error.code,
        ErrorCodes.internal,
      );
    });
  }
}
