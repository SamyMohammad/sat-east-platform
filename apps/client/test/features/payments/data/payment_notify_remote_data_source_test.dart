import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('PAY-12: posts order_id and the wire event to notify-payment', () async {
    final calls = <(String, Map<String, Object?>)>[];
    final source = PaymentNotifyRemoteDataSource((path, body) async {
      calls.add((path, body));
      return {'ok': true, 'sent': true};
    });

    final result = await source.notify('o1', PaymentEmailEvent.rejected);

    expect(result, isA<Success<void>>());
    expect(calls.single.$1, 'notify-payment');
    expect(calls.single.$2, {'order_id': 'o1', 'event': 'rejected'});
  });

  test('PAY-12: a function error becomes a Failure with its code', () async {
    final source = PaymentNotifyRemoteDataSource(
      (_, _) async => throw const FunctionException(
        status: 403,
        details: {
          'error': {'code': 'forbidden', 'message': 'forbidden'},
        },
      ),
    );

    final result = await source.notify('o1', PaymentEmailEvent.approved);

    expect((result as Failure<void>).error.code, ErrorCodes.forbidden);
  });

  test('PAY-12: any other error becomes a Failure, never a throw', () async {
    final source = PaymentNotifyRemoteDataSource(
      (_, _) async => throw StateError('offline'),
    );

    final result = await source.notify('o1', PaymentEmailEvent.requested);

    expect(result, isA<Failure<void>>());
  });
}
