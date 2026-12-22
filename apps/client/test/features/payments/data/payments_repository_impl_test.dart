import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
import 'package:sat_east_client/features/payments/data/datasources/payments_remote_data_source.dart';
import 'package:sat_east_client/features/payments/data/repositories/payments_repository_impl.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/fakes/fake_rpc.dart';
import '../payments_fixtures.dart';

void main() {
  late FakeRpc rpc;
  late List<String> uploaded;
  Object? uploadError;
  late PaymentsRepositoryImpl repository;
  late List<(String, Map<String, Object?>)> edgeCalls;

  setUp(() {
    rpc = FakeRpc();
    uploaded = [];
    uploadError = null;
    edgeCalls = [];
    repository = PaymentsRepositoryImpl(
      PaymentsRemoteDataSource(
        rpc.call,
        (path, bytes, contentType) async {
          // Tests inject arbitrary exception types.
          // ignore: only_throw_errors
          if (uploadError != null) throw uploadError!;
          uploaded.add(path);
        },
        () => 'user-1',
        readRefundWindow: () async => {'value': 48},
        now: () => DateTime.fromMillisecondsSinceEpoch(1),
        random: Random(2),
      ),
      PaymentNotifyRemoteDataSource((path, body) async {
        edgeCalls.add((path, body));
        return null;
      }),
    );
  });

  test('PAY-11: getRefundWindowHours returns the setting', () async {
    final result = await repository.getRefundWindowHours();

    expect((result as Success<int>).value, 48);
  });

  test('PAY-12: notifyPayment posts the order and event to the api', () async {
    final result = await repository.notifyPayment(
      'order-1',
      PaymentEmailEvent.requested,
    );

    expect(result, isA<Success<void>>());
    expect(edgeCalls.single.$1, 'notify-payment');
    expect(edgeCalls.single.$2, {'order_id': 'order-1', 'event': 'requested'});
  });

  test('PAY-02: createOrder delegates', () async {
    rpc.response = createOrderPayload();

    final result = await repository.createOrder(
      courseId: 'course-1',
      method: PaymentMethod.wallet,
      testDate: DateTime(2027, 3, 5),
    );

    expect((result as Success<Order>).value.id, 'order-1');
    expect(rpc.calls.single.$2['p_coupon_code'], isNull);
  });

  test('PAY-02: cancelOrder delegates', () async {
    rpc.response = {'ok': true, 'order_id': 'o', 'status': 'cancelled'};

    expect(await repository.cancelOrder('o'), isA<Success<void>>());
    expect(rpc.calls.single.$1, 'cancel_my_order');
  });

  test('PAY-10: getMyOrders delegates', () async {
    rpc.response = [orderJson()];

    final result = await repository.getMyOrders(courseId: 'course-1');

    expect((result as Success<List<Order>>).value, hasLength(1));
  });

  test('PAY-02: submitProof uploads first, then submits that path', () async {
    rpc.response = {'ok': true, 'order_id': 'o', 'status': 'under_review'};

    final result = await repository.submitProof(
      orderId: 'o',
      reference: 'REF1234',
      sender: 'Sam',
      proof: image(),
    );

    expect(result, isA<Success<void>>());
    expect(uploaded, hasLength(1));
    expect(rpc.calls.single.$2['p_screenshot_path'], uploaded.single);
  });

  test('PAY-02: an upload failure skips the RPC', () async {
    uploadError = const StorageException('big', statusCode: '413');

    final result = await repository.submitProof(
      orderId: 'o',
      reference: 'REF1234',
      sender: 'Sam',
      proof: image(),
    );

    expect((result as Failure<void>).error.code, ErrorCodes.proofTooLarge);
    expect(rpc.calls, isEmpty);
  });

  test('PAY-02: an RPC error is returned after a good upload', () async {
    rpc.response = {'ok': false, 'error': 'duplicate_reference'};

    final result = await repository.submitProof(
      orderId: 'o',
      reference: 'REF1234',
      sender: 'Sam',
      proof: image(),
    );

    expect((result as Failure<void>).error.code, ErrorCodes.duplicateReference);
  });
}
