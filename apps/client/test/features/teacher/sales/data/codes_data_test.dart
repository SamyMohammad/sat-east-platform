import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/activation_codes_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/repositories/activation_codes_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/fakes/fake_rpc.dart';
import '../codes_fixtures.dart';

T _ok<T>(Result<T> result) => (result as Success<T>).value;
AppError _fail<T>(Result<T> result) => (result as Failure<T>).error;

void main() {
  late FakeRpc rpc;
  late ActivationCodesRepositoryImpl repo;
  setUp(() {
    rpc = FakeRpc();
    repo = ActivationCodesRepositoryImpl(
      ActivationCodesRemoteDataSource(rpc.call),
    );
  });

  group('listBatches', () {
    test('PAY-06: maps the page and sends the page number', () async {
      rpc.response = pageJson(
        rows: [
          batchJson(),
          batchJson(id: 'b2', extra: {'note': null, 'redeemed_count': 0}),
        ],
        total: 2,
        maxCount: 80,
      );
      final page = _ok(await repo.listBatches(3));
      expect(rpc.calls.single.$1, 'teacher_list_code_batches');
      expect(rpc.calls.single.$2, {'p_page': 3});
      expect(page.total, 2);
      expect(page.maxCount, 80);
      expect(page.rows[0].note, 'Spring class');
      expect(page.rows[0].courseTitle, 'SAT Math');
      expect(page.rows[0].codeCount, 25);
      expect(page.rows[0].redeemedCount, 7);
      expect(page.rows[0].createdAt, DateTime.utc(2026, 12, 5, 10));
      expect(page.rows[1].note, isNull);
    });

    test('PAY-06: a blank note is no label', () async {
      rpc.response = pageJson(
        rows: [
          batchJson(extra: {'note': '  '}),
        ],
      );
      expect(_ok(await repo.listBatches(1)).rows.single.note, isNull);
    });

    test('PAY-06: an empty page is a success', () async {
      rpc.response = pageJson(rows: [], total: 0);
      expect(_ok(await repo.listBatches(1)).rows, isEmpty);
    });

    for (final bad in <Object?>[
      null,
      <Object>[],
      {...pageJson(), 'rows': 'x'},
      {...pageJson(), 'total': -1},
      {...pageJson(), 'max_count': null},
      pageJson(
        rows: [
          batchJson(extra: {'batch_id': ''}),
        ],
      ),
      pageJson(
        rows: [
          batchJson(extra: {'code_count': 'many'}),
        ],
      ),
      pageJson(
        rows: [
          batchJson(extra: {'created_at': 'soon'}),
        ],
      ),
      pageJson(
        rows: [
          batchJson(extra: {'note': 5}),
        ],
      ),
    ]) {
      test('PAY-06: listBatches rejects payload', () async {
        rpc.response = bad;
        expect(_fail(await repo.listBatches(1)).code, ErrorCodes.internal);
      });
    }

    test('PAY-06: maps a Postgrest error', () async {
      rpc.error = const PostgrestException(message: 'forbidden');
      expect(_fail(await repo.listBatches(1)).code, ErrorCodes.forbidden);
    });

    test('PAY-06: maps a transport error to network', () async {
      rpc.error = const SocketException('offline');
      expect(_fail(await repo.listBatches(1)).code, ErrorCodes.network);
    });
  });

  group('getBatch', () {
    test('PAY-06: maps codes with and without a student', () async {
      rpc.response = detailJson(
        codes: [
          redeemedCodeJson(),
          redeemedCodeJson(
            id: 'k5',
            code: 'ZZZZZZZZ2222',
            name: null,
            email: null,
          ),
          codeJson(),
        ],
      );
      final result = _ok(await repo.getBatch('b1'));
      expect(rpc.calls.single.$1, 'teacher_get_code_batch');
      expect(rpc.calls.single.$2, {'p_batch_id': 'b1'});
      expect(result.batch.batchId, 'b1');
      expect(result.codes, hasLength(3));
      expect(result.codes[0].studentName, 'Sara Ali');
      expect(result.codes[0].studentEmail, 'sara@example.com');
      expect(result.codes[0].redeemedAt, DateTime.utc(2026, 12, 8, 9));
      expect(result.codes[1].isRedeemed, isTrue);
      expect(result.codes[1].studentName, isNull);
      expect(result.codes[2].isRedeemed, isFalse);
    });

    for (final bad in <Object?>[
      null,
      <Object>[],
      {'batch': batchJson()},
      {'codes': <Object>[]},
      detailJson(batchRow: {'batch_id': 5}),
      detailJson(codes: [codeJson(code: '')]),
      detailJson(
        codes: [
          codeJson(extra: {'redeemed_at': 'x'}),
        ],
      ),
      {
        'batch': batchJson(),
        'codes': ['x'],
      },
    ]) {
      test('PAY-06: getBatch rejects payload', () async {
        rpc.response = bad;
        expect(_fail(await repo.getBatch('b1')).code, ErrorCodes.internal);
      });
    }

    test('PAY-06: keeps invalid_input for an unknown batch', () async {
      rpc.error = const PostgrestException(message: 'invalid_input');
      expect(_fail(await repo.getBatch('x')).code, ErrorCodes.invalidInput);
    });
  });

  group('generate', () {
    test(
      'PAY-06: sends the three parameters and returns the batch id',
      () async {
        rpc.response = {'ok': true, 'batch_id': 'b9', 'count': 12};
        final id = _ok(
          await repo.generate(courseId: 'c1', count: 12, label: 'Spring class'),
        );
        expect(id, 'b9');
        expect(rpc.calls.single.$1, 'teacher_generate_activation_codes');
        expect(rpc.calls.single.$2, {
          'p_course_id': 'c1',
          'p_count': 12,
          'p_note': 'Spring class',
        });
      },
    );

    for (final bad in <Object?>[
      null,
      {'ok': false, 'batch_id': 'b'},
      {'ok': true},
      {'ok': true, 'batch_id': ''},
      {'ok': true, 'batch_id': 3},
    ]) {
      test('PAY-06: generate rejects response $bad', () async {
        rpc.response = bad;
        expect(
          _fail(await repo.generate(courseId: 'c1', count: 1, label: 'x')).code,
          ErrorCodes.internal,
        );
      });
    }

    for (final code in [
      ErrorCodes.invalidInput,
      ErrorCodes.forbidden,
      ErrorCodes.internal,
    ]) {
      test('PAY-06: generate keeps the server code $code', () async {
        rpc.error = PostgrestException(message: code);
        expect(
          _fail(await repo.generate(courseId: 'c1', count: 1, label: 'x')).code,
          code,
        );
      });
    }

    test('PAY-06: a transport failure is network', () async {
      rpc.error = const SocketException('offline');
      expect(
        _fail(await repo.generate(courseId: 'c1', count: 1, label: 'x')).code,
        ErrorCodes.network,
      );
    });
  });
}
