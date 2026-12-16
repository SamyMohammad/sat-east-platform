import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/data/datasources/account_deletion_remote_data_source.dart';
import 'package:sat_east_client/features/auth/domain/entities/account_deletion_status.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/fakes/fake_rpc.dart';

void main() {
  late FakeRpc rpc;
  late AccountDeletionRemoteDataSource source;

  setUp(() {
    rpc = FakeRpc();
    source = AccountDeletionRemoteDataSource(rpc.call);
  });

  group('A5: status', () {
    test('A5: calls get_my_account_deletion with no params', () async {
      rpc.response = {'scheduled_for': null, 'grace_days': 7};

      await source.status();

      expect(rpc.calls.single.$1, 'get_my_account_deletion');
      expect(rpc.calls.single.$2, isEmpty);
    });

    test('A5: nothing scheduled keeps the grace days', () async {
      rpc.response = {'scheduled_for': null, 'grace_days': 7};

      final result = await source.status();

      expect(
        (result as Success<AccountDeletionStatus>).value,
        const AccountDeletionStatus(graceDays: 7),
      );
    });

    test('A5: parses a scheduled date as UTC', () async {
      rpc.response = {
        'scheduled_for': '2026-12-23T00:16:31+00:00',
        'grace_days': 7,
      };

      final result = await source.status();

      expect(
        (result as Success<AccountDeletionStatus>).value.scheduledFor,
        DateTime.utc(2026, 12, 23, 0, 16, 31),
      );
    });

    test('A5: missing grace_days is malformed', () async {
      rpc.response = {'scheduled_for': null};

      final result = await source.status();

      expect(
        (result as Failure<AccountDeletionStatus>).error.code,
        ErrorCodes.internal,
      );
    });
  });

  group('A5: request', () {
    test('A5: sends the password as p_password', () async {
      rpc.response = {'ok': true, 'scheduled_for': '2026-12-23T00:00:00Z'};

      await source.request('Secret-1');

      expect(rpc.calls.single.$1, 'request_account_deletion');
      expect(rpc.calls.single.$2, {'p_password': 'Secret-1'});
    });

    test('A5: ok returns the scheduled date', () async {
      rpc.response = {'ok': true, 'scheduled_for': '2026-12-23T00:00:00Z'};

      final result = await source.request('Secret-1');

      expect(
        (result as Success<DateTime>).value,
        DateTime.utc(2026, 12, 23),
      );
    });

    for (final code in [
      ErrorCodes.wrongPassword,
      ErrorCodes.accountHasOpenPayment,
    ]) {
      test('A5: returned $code is a failure with that code', () async {
        rpc.response = {'ok': false, 'error': code};

        final result = await source.request('Secret-1');

        expect((result as Failure<DateTime>).error.code, code);
      });
    }

    test('A5: an unknown returned error is malformed', () async {
      rpc.response = {'ok': false, 'error': 'surprise'};

      final result = await source.request('Secret-1');

      expect((result as Failure<DateTime>).error.code, ErrorCodes.internal);
    });

    test('A5: maps a raised rate_limited', () async {
      rpc.error = const PostgrestException(message: ErrorCodes.rateLimited);

      final result = await source.request('Secret-1');

      expect((result as Failure<DateTime>).error.code, ErrorCodes.rateLimited);
    });
  });

  group('A5: cancel', () {
    test('A5: calls cancel_account_deletion and succeeds on ok', () async {
      rpc.response = {'ok': true};

      final result = await source.cancel();

      expect(rpc.calls.single.$1, 'cancel_account_deletion');
      expect(result, isA<Success<void>>());
    });

    test('A5: maps a raised not_authenticated', () async {
      rpc.error = const PostgrestException(
        message: ErrorCodes.notAuthenticated,
      );

      final result = await source.cancel();

      expect(
        (result as Failure<void>).error.code,
        ErrorCodes.notAuthenticated,
      );
    });
  });
}
