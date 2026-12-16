import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/sales_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/payment_request_model.dart';
import 'package:sat_east_client/features/teacher/sales/data/repositories/sales_repository_impl.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/fakes/fake_rpc.dart';
import '../sales_fixtures.dart';

Map<String, Object?> _page(List<Map<String, Object?>> rows, {int total = 1}) =>
    {'total': total, 'page': 1, 'page_size': 20, 'rows': rows};

void main() {
  group('models', () {
    test('PAY-03: fromJson maps a full row with proof', () {
      final row = request(
        status: 'rejected',
        extra: {
          'reject_reason': 'Amount mismatch',
          'decided_at': '2026-12-09T12:00:00Z',
        },
      );
      expect(row.orderId, 'o1');
      expect(row.status, OrderStatus.rejected);
      expect(row.studentLabel, 'Sara Ali');
      expect(row.studentEmail, 'sara@example.com');
      expect(row.amountMinor, 120000);
      expect(row.method, PaymentMethod.instapay);
      expect(row.targetTestDate, DateTime.parse('2027-03-13'));
      expect(row.rejectReason, 'Amount mismatch');
      expect(row.decidedAt, DateTime.parse('2026-12-09T12:00:00Z'));
      expect(row.proof?.reference, 'REF-o1');
      expect(row.proof?.screenshotPath, 'u/o1/proof_1.png');
    });

    test('PAY-03: fromJson accepts a null proof and null optionals', () {
      final row = request(
        proof: null,
        extra: {
          'student_name': null,
          'payment_method': null,
          'target_test_date': null,
        },
      );
      expect(row.proof, isNull);
      expect(row.method, isNull);
      expect(row.targetTestDate, isNull);
      expect(row.studentLabel, 'sara@example.com');
    });

    test("A5: a deleted student's order keeps its row", () {
      final row = request(
        extra: {
          'student_id': null,
          'student_name': null,
          'student_email': null,
        },
      );
      expect(row.isStudentDeleted, isTrue);
      expect(row.studentEmail, isNull);
      expect(row.studentLabel, 'Deleted account');
      expect(row.amountMinor, 120000);
    });

    for (final bad in <Map<String, Object?>>[
      {'status': 'nope'},
      {'amount_minor': 'x'},
      {'order_id': ''},
      {'proof': 'x'},
      {'created_at': null},
    ]) {
      test('PAY-03: fromJson rejects $bad', () {
        expect(
          () => paymentRequestFromJson({...requestJson(), ...bad}),
          throwsA(anyOf(isA<FormatException>(), isA<TypeError>())),
        );
      });
    }

    test('PAY-03: page maths for a middle page', () {
      final page = PaymentRequestsPage(
        total: 45,
        page: 2,
        pageSize: 20,
        rows: [
          request(id: 'a'),
          request(id: 'b'),
        ],
      );
      expect(page.hasNext, isTrue);
      expect(page.hasPrevious, isTrue);
      expect(page.start, 21);
      expect(page.end, 22);
      expect(page.byId('b')?.orderId, 'b');
      expect(page.byId('zzz'), isNull);
      expect(page.byId(null), isNull);
    });

    test('PAY-03: an empty page has no range', () {
      final page = pageOf(const []);
      expect([page.start, page.end], [0, 0]);
      expect(page.hasNext, isFalse);
      expect(page.hasPrevious, isFalse);
    });
  });

  group('data source', () {
    late FakeRpc rpc;
    late SalesRepositoryImpl repo;
    late List<String> downloads;
    Object? downloadError;

    setUp(() {
      rpc = FakeRpc();
      downloads = [];
      downloadError = null;
      repo = SalesRepositoryImpl(
        SalesRemoteDataSource(rpc.call, (path) async {
          downloads.add(path);
          // Tests inject arbitrary exception types.
          // ignore: only_throw_errors
          if (downloadError != null) throw downloadError!;
          return tinyPng;
        }),
        PaymentNotifyRemoteDataSource((_, _) async => null),
      );
    });

    test('PAY-03: listRequests sends status and page', () async {
      rpc.response = _page([requestJson()], total: 41);
      final result = await repo.listRequests(
        status: OrderStatus.approved,
        page: 3,
      );
      final page = (result as Success<PaymentRequestsPage>).value;
      expect(page.total, 41);
      expect(page.rows.single.orderId, 'o1');
      expect(rpc.calls.single.$1, 'list_payment_requests');
      expect(rpc.calls.single.$2, {'p_status': 'approved', 'p_page': 3});
    });

    test('PAY-03: listRequests sends a null status for All', () async {
      rpc.response = _page(const []);
      await repo.listRequests(status: null, page: 1);
      expect(rpc.calls.single.$2, {'p_status': null, 'p_page': 1});
    });

    for (final code in [
      ErrorCodes.forbidden,
      ErrorCodes.notAuthenticated,
      ErrorCodes.invalidInput,
    ]) {
      test('PAY-03: listRequests maps $code', () async {
        rpc.error = PostgrestException(message: code);
        final result = await repo.listRequests(status: null, page: 1);
        expect((result as Failure<PaymentRequestsPage>).error.code, code);
      });
    }

    test('PAY-03: listRequests maps a network error', () async {
      rpc.error = const SocketException('offline');
      final result = await repo.listRequests(status: null, page: 1);
      expect(
        (result as Failure<PaymentRequestsPage>).error.code,
        ErrorCodes.network,
      );
    });

    test('PAY-03: listRequests rejects a malformed payload', () async {
      rpc.response = {'total': 1, 'page': 1, 'page_size': 20, 'rows': 'x'};
      final result = await repo.listRequests(status: null, page: 1);
      expect(
        (result as Failure<PaymentRequestsPage>).error.code,
        ErrorCodes.internal,
      );
    });

    test('PAY-03: approve calls the RPC with the order id', () async {
      rpc.response = {'ok': true, 'order_id': 'o1'};
      expect(await repo.approve('o1'), isA<Success<void>>());
      expect(rpc.calls.single.$1, 'approve_payment_request');
      expect(rpc.calls.single.$2, {'p_order_id': 'o1'});
    });

    for (final code in [
      ErrorCodes.invalidState,
      ErrorCodes.forbidden,
      ErrorCodes.alreadyEnrolled,
      ErrorCodes.orderNotFound,
    ]) {
      test('PAY-03: approve maps $code', () async {
        rpc.error = PostgrestException(message: code);
        expect((await repo.approve('o1') as Failure<void>).error.code, code);
      });
    }

    test('PAY-03: reject sends the order id and reason', () async {
      rpc.response = {'ok': true, 'order_id': 'o1'};
      expect(await repo.reject('o1', 'Wrong amount'), isA<Success<void>>());
      expect(rpc.calls.single.$1, 'reject_payment_request');
      expect(rpc.calls.single.$2, {
        'p_order_id': 'o1',
        'p_reason': 'Wrong amount',
      });
    });

    test('PAY-03: reject maps invalid_state and invalid_input', () async {
      rpc.error = const PostgrestException(message: ErrorCodes.invalidState);
      expect(
        (await repo.reject('o1', 'x') as Failure<void>).error.code,
        ErrorCodes.invalidState,
      );
      rpc.error = const PostgrestException(message: ErrorCodes.invalidInput);
      expect(
        (await repo.reject('o1', 'x') as Failure<void>).error.code,
        ErrorCodes.invalidInput,
      );
    });

    test('PAY-03: a decision without ok:true is internal', () async {
      rpc.response = {'ok': false};
      expect(
        (await repo.approve('o1') as Failure<void>).error.code,
        ErrorCodes.internal,
      );
    });

    test(
      'PAY-11: refund calls teacher_refund_order with the order id',
      () async {
        rpc.response = {'ok': true, 'order_id': 'o1'};
        expect(await repo.refund('o1'), isA<Success<void>>());
        expect(rpc.calls.single.$1, 'teacher_refund_order');
        expect(rpc.calls.single.$2, {'p_order_id': 'o1'});
      },
    );

    for (final code in [
      ErrorCodes.refundWindowClosed,
      ErrorCodes.invalidState,
      ErrorCodes.forbidden,
      ErrorCodes.orderNotFound,
    ]) {
      test('PAY-11: refund maps $code', () async {
        rpc.error = PostgrestException(message: code);
        expect((await repo.refund('o1') as Failure<void>).error.code, code);
      });
    }

    test('PAY-11: refund maps a network error', () async {
      rpc.error = const SocketException('offline');
      expect(
        (await repo.refund('o1') as Failure<void>).error.code,
        ErrorCodes.network,
      );
    });

    test('PAY-11: a refund without ok:true is internal', () async {
      rpc.response = {'ok': false};
      expect(
        (await repo.refund('o1') as Failure<void>).error.code,
        ErrorCodes.internal,
      );
    });

    test('PAY-03: downloadProof returns the bytes', () async {
      final result = await repo.downloadProof('u/o1/p.png');
      expect((result as Success<Uint8List>).value, tinyPng);
      expect(downloads, ['u/o1/p.png']);
    });

    test('PAY-03: a 404 storage error maps to proof_not_found', () async {
      downloadError = const StorageException(
        'Object not found',
        statusCode: '404',
      );
      final result = await repo.downloadProof('u/o1/p.png');
      expect(
        (result as Failure<Uint8List>).error,
        const AppError(ErrorCodes.proofNotFound),
      );
    });

    test('PAY-03: a not-found message without a status maps too', () async {
      downloadError = const StorageException(
        'Object not found',
        error: 'not_found',
      );
      expect(
        ((await repo.downloadProof('p')) as Failure<Uint8List>).error.code,
        ErrorCodes.proofNotFound,
      );
    });

    test('PAY-03: other storage errors are internal, path not kept', () async {
      downloadError = const StorageException(
        'boom u/o1/p.png',
        statusCode: '500',
      );
      final error =
          ((await repo.downloadProof('u/o1/p.png')) as Failure<Uint8List>)
              .error;
      expect(error.code, ErrorCodes.internal);
      expect(error.message, isNull);
    });

    test('PAY-03: a download network error maps to network', () async {
      downloadError = const SocketException('offline');
      expect(
        ((await repo.downloadProof('p')) as Failure<Uint8List>).error.code,
        ErrorCodes.network,
      );
    });
  });
}
