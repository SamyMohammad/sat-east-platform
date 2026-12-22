import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/data/datasources/payments_remote_data_source.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/fakes/fake_rpc.dart';
import '../payments_fixtures.dart';

void main() {
  late FakeRpc rpc;
  late List<(String, Uint8List, String)> uploads;
  Object? uploadError;
  String? uid;
  Object? settingsRow;
  Object? settingsError;
  late PaymentsRemoteDataSource source;

  setUp(() {
    rpc = FakeRpc()..response = createOrderPayload();
    uploads = [];
    uploadError = null;
    uid = 'user-1';
    settingsRow = {'value': 24};
    settingsError = null;
    source = PaymentsRemoteDataSource(
      rpc.call,
      (path, bytes, contentType) async {
        if (uploadError != null) {
          // Tests inject arbitrary exception types.
          // ignore: only_throw_errors
          throw uploadError!;
        }
        uploads.add((path, bytes, contentType));
      },
      () => uid,
      readRefundWindow: () async {
        if (settingsError != null) {
          // Tests inject arbitrary exception types.
          // ignore: only_throw_errors
          throw settingsError!;
        }
        return settingsRow! as Map<String, dynamic>;
      },
      now: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      random: Random(1),
    );
  });

  AppError failure<T>(Result<T> r) => (r as Failure<T>).error;

  Future<Result<Order>> create() => source.createOrder(
    courseId: 'course-1',
    method: PaymentMethod.wallet,
    testDate: DateTime(2027, 3, 5, 0, 15),
    couponCode: 'SAVE',
  );

  group('getRefundWindowHours', () {
    test('PAY-11: reads the hours from the settings row', () async {
      final result = await source.getRefundWindowHours();

      expect((result as Success<int>).value, 24);
    });

    for (final row in <Map<String, dynamic>>[
      {'value': 'x'},
      {'value': 1.5},
      {'value': 0},
      {'value': null},
      <String, dynamic>{},
    ]) {
      test('PAY-11: malformed row $row is internal', () async {
        settingsRow = row;

        expect(
          failure(await source.getRefundWindowHours()).code,
          ErrorCodes.internal,
        );
      });
    }

    test('PAY-11: a raised error is mapped', () async {
      settingsError = const PostgrestException(
        message: ErrorCodes.notAuthenticated,
      );

      expect(
        failure(await source.getRefundWindowHours()).code,
        ErrorCodes.notAuthenticated,
      );
    });
  });

  group('createOrder', () {
    test('PAY-02: sends the params and merges the receiver', () async {
      final result = await create();

      final order = (result as Success<Order>).value;
      expect(order.amountMinor, 150000);
      expect(order.method, PaymentMethod.wallet);
      expect(order.receiver, isNotNull);
      expect(rpc.calls.single.$1, 'create_order');
      expect(rpc.calls.single.$2, {
        'p_course_id': 'course-1',
        'p_method': 'wallet',
        'p_target_test_date': '2027-03-05',
        'p_coupon_code': 'SAVE',
      });
    });

    for (final code in [
      ErrorCodes.courseNotFound,
      ErrorCodes.alreadyEnrolled,
      ErrorCodes.orderOpenExists,
      ErrorCodes.priceUnavailable,
      ErrorCodes.invalidCoupon,
    ]) {
      test('PAY-02: returned $code maps to that code', () async {
        rpc.response = {'ok': false, 'error': code, 'order_id': 'x'};

        expect(failure(await create()).code, code);
      });
    }

    test('PAY-02: an unknown returned error is malformed', () async {
      rpc.response = {'ok': false, 'error': 'order_not_open'};

      expect(failure(await create()).code, ErrorCodes.internal);
    });

    for (final raw in <Object?>[
      null,
      'x',
      {'ok': true},
      {'ok': true, 'order': 'x'},
      {'ok': 'yes'},
    ]) {
      test('PAY-02: malformed payload $raw is internal', () async {
        rpc.response = raw;

        expect(failure(await create()).code, ErrorCodes.internal);
      });
    }

    for (final code in [
      ErrorCodes.rateLimited,
      ErrorCodes.notAuthenticated,
      ErrorCodes.invalidInput,
    ]) {
      test('PAY-02: raised $code is mapped', () async {
        rpc.error = PostgrestException(message: code);

        expect(failure(await create()).code, code);
      });
    }

    test('PAY-02: a transport failure is network', () async {
      rpc.error = Exception('boom');

      expect(failure(await create()).code, ErrorCodes.internal);
    });
  });

  group('cancelOrder', () {
    test('PAY-02: success', () async {
      rpc.response = {'ok': true, 'order_id': 'o', 'status': 'cancelled'};

      final result = await source.cancelOrder('o');

      expect(result, isA<Success<void>>());
      expect(rpc.calls.single.$1, 'cancel_my_order');
      expect(rpc.calls.single.$2, {'p_order_id': 'o'});
    });

    for (final code in [ErrorCodes.orderNotFound, ErrorCodes.orderNotOpen]) {
      test('PAY-02: returned $code', () async {
        rpc.response = {'ok': false, 'error': code};

        expect(failure(await source.cancelOrder('o')).code, code);
      });
    }

    test('PAY-02: raised rate_limited', () async {
      rpc.error = const PostgrestException(message: 'rate_limited');

      expect(
        failure(await source.cancelOrder('o')).code,
        ErrorCodes.rateLimited,
      );
    });

    test('PAY-02: an unexpected returned error is internal', () async {
      rpc.response = {'ok': false, 'error': 'weird'};

      expect(failure(await source.cancelOrder('o')).code, ErrorCodes.internal);
    });
  });

  group('submitProof', () {
    Future<Result<void>> submit() => source.submitProof(
      orderId: 'o',
      reference: 'REF1234',
      sender: 'Sam',
      path: 'user-1/o/proof_1_abc.png',
    );

    test('PAY-02: success sends the path', () async {
      rpc.response = {'ok': true, 'order_id': 'o', 'status': 'under_review'};

      expect(await submit(), isA<Success<void>>());
      expect(rpc.calls.single.$1, 'submit_payment_proof');
      expect(rpc.calls.single.$2, {
        'p_order_id': 'o',
        'p_reference': 'REF1234',
        'p_sender': 'Sam',
        'p_screenshot_path': 'user-1/o/proof_1_abc.png',
      });
    });

    for (final code in [
      ErrorCodes.orderNotFound,
      ErrorCodes.orderNotOpen,
      ErrorCodes.orderExpired,
      ErrorCodes.proofMissing,
      ErrorCodes.duplicateReference,
    ]) {
      test('PAY-02: returned $code', () async {
        rpc.response = {'ok': false, 'error': code};

        expect(failure(await submit()).code, code);
      });
    }

    for (final code in [ErrorCodes.rateLimited, ErrorCodes.invalidInput]) {
      test('PAY-02: raised $code', () async {
        rpc.error = PostgrestException(message: code);

        expect(failure(await submit()).code, code);
      });
    }

    test('PAY-02: the error never carries the reference or path', () async {
      rpc.error = const PostgrestException(message: 'invalid_input');

      final error = failure(await submit());

      expect('$error', isNot(contains('REF1234')));
      expect('$error', isNot(contains('user-1')));
    });
  });

  group('getMyOrders', () {
    test('PAY-10: parses the list in order and sends the course', () async {
      rpc.response = [
        orderJson(id: 'a'),
        orderJson(id: 'b', status: 'approved'),
      ];

      final result = await source.getMyOrders(courseId: 'course-1');

      final orders = (result as Success<List<Order>>).value;
      expect(orders.map((o) => o.id), ['a', 'b']);
      expect(rpc.calls.single.$1, 'get_my_orders');
      expect(rpc.calls.single.$2, {'p_course_id': 'course-1'});
    });

    test('PAY-10: an empty list is success', () async {
      rpc.response = <Object?>[];

      expect(
        (await source.getMyOrders() as Success<List<Order>>).value,
        isEmpty,
      );
      expect(rpc.calls.single.$2, {'p_course_id': null});
    });

    test('PAY-10: a non-list payload is internal', () async {
      rpc.response = {'ok': true};

      expect(failure(await source.getMyOrders()).code, ErrorCodes.internal);
    });

    test('PAY-10: one malformed row fails the call', () async {
      rpc.response = [orderJson(), orderJson(status: 'bogus')];

      expect(failure(await source.getMyOrders()).code, ErrorCodes.internal);
    });

    test('PAY-10: raised not_authenticated', () async {
      rpc.error = const PostgrestException(message: 'not_authenticated');

      expect(
        failure(await source.getMyOrders()).code,
        ErrorCodes.notAuthenticated,
      );
    });
  });

  group('uploadProof', () {
    test('PAY-02: uploads under uid/order with a unique name', () async {
      final result = await source.uploadProof('o', image());

      final path = (result as Success<String>).value;
      expect(
        path,
        matches(RegExp(r'^user-1/o/proof_1700000000000_[a-z0-9]{6}\.png$')),
      );
      expect(uploads.single.$1, path);
      expect(uploads.single.$3, 'image/png');
      expect(uploads.single.$2, [1, 2, 3]);
    });

    test('PAY-02: two uploads get different names', () async {
      final a =
          (await source.uploadProof('o', image()) as Success<String>).value;
      final b =
          (await source.uploadProof('o', image()) as Success<String>).value;

      expect(a, isNot(b));
    });

    for (final (mime, ext) in [
      ('image/jpeg', 'jpg'),
      ('image/png', 'png'),
      ('image/webp', 'webp'),
    ]) {
      test('PAY-02: $mime uses extension $ext', () async {
        final result = await source.uploadProof('o', image(mime: mime));

        expect((result as Success<String>).value, endsWith('.$ext'));
        expect(uploads.single.$3, mime);
      });
    }

    test('PAY-02: an unsupported mime type is invalid_file_type', () async {
      final result = await source.uploadProof('o', image(mime: 'image/gif'));

      expect(failure(result).code, ErrorCodes.invalidFileType);
      expect(uploads, isEmpty);
    });

    test('PAY-02: signed out is not_authenticated', () async {
      uid = null;

      expect(
        failure(await source.uploadProof('o', image())).code,
        ErrorCodes.notAuthenticated,
      );
    });

    final storageCases = <String, (StorageException, String)>{
      '413 status': (
        const StorageException('big', statusCode: '413'),
        ErrorCodes.proofTooLarge,
      ),
      'too large text': (
        const StorageException('The object exceeded the maximum allowed size'),
        ErrorCodes.proofTooLarge,
      ),
      '415 status': (
        const StorageException('nope', statusCode: '415'),
        ErrorCodes.invalidFileType,
      ),
      'mime text': (
        const StorageException('mime type image/gif is not supported'),
        ErrorCodes.invalidFileType,
      ),
      'other': (
        const StorageException('boom', statusCode: '500'),
        ErrorCodes.internal,
      ),
    };
    for (final entry in storageCases.entries) {
      test('PAY-02: storage ${entry.key} maps to ${entry.value.$2}', () async {
        uploadError = entry.value.$1;

        final error = failure(await source.uploadProof('o', image()));

        expect(error.code, entry.value.$2);
        expect(error.message, isNull);
      });
    }

    test('PAY-02: a non-storage upload error is internal', () async {
      uploadError = Exception('x');

      expect(
        failure(await source.uploadProof('o', image())).code,
        ErrorCodes.internal,
      );
    });
  });
}
