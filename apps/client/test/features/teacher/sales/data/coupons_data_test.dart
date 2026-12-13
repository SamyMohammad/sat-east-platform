import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/coupons_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/repositories/coupons_repository_impl.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/fakes/fake_rpc.dart';
import '../coupons_fixtures.dart';

T _ok<T>(Result<T> result) => (result as Success<T>).value;
AppError _fail<T>(Result<T> result) => (result as Failure<T>).error;

void main() {
  late FakeRpc rpc;
  late CouponsRepositoryImpl repo;
  setUp(() {
    rpc = FakeRpc();
    repo = CouponsRepositoryImpl(CouponsRemoteDataSource(rpc.call));
  });

  group('list', () {
    test('PAY-05: maps percent and fixed coupons', () async {
      rpc.response = [
        couponJson(),
        couponJson(
          id: 'cp2',
          code: 'OFF200',
          extra: {
            'percent_off': null,
            'amount_off_minor': 20000,
            'currency': 'EGP',
            'status': 'used_up',
            'locked': true,
          },
        ),
      ];
      final coupons = _ok(await repo.list());
      expect(rpc.calls.single.$1, 'teacher_list_coupons');
      expect(rpc.calls.single.$2, isEmpty);
      expect(coupons[0].discount, const PercentDiscount(10));
      expect(coupons[0].courseTitle, 'SAT Math');
      expect(coupons[0].maxUses, 20);
      expect(coupons[0].usedCount, 3);
      expect(
        coupons[0].expiresAt,
        couponExpiryInstant(DateTime(2026, 12, 31)),
      );
      expect(coupons[0].status, CouponStatus.active);
      expect(coupons[0].locked, isFalse);
      expect(coupons[1].discount, const FixedDiscount(20000));
      expect(coupons[1].status, CouponStatus.usedUp);
      expect(coupons[1].locked, isTrue);
    });

    test('PAY-05: accepts null course, max uses and expiry', () async {
      rpc.response = [
        couponJson(
          extra: {
            'course_id': null,
            'course_title': null,
            'max_uses': null,
            'expires_at': null,
          },
        ),
      ];
      final coupon = _ok(await repo.list()).single;
      expect(coupon.courseId, isNull);
      expect(coupon.courseTitle, isNull);
      expect(coupon.maxUses, isNull);
      expect(coupon.expiresAt, isNull);
    });

    test('PAY-05: a coupon made in SQL does not fail the list', () async {
      rpc.response = [
        couponJson(
          code: 'old code',
          extra: {
            'percent_off': null,
            'amount_off_minor': 5000,
            'currency': null,
          },
        ),
      ];
      final coupon = _ok(await repo.list()).single;
      expect(coupon.code, 'old code');
      expect(coupon.discount, const FixedDiscount(5000));
    });

    test('PAY-05: an empty list is a success', () async {
      rpc.response = <Object>[];
      expect(_ok(await repo.list()), isEmpty);
    });

    for (final bad in <Object?>[
      null,
      {'rows': 1},
      ['x'],
      [couponJson(code: '')],
      [
        couponJson(extra: {'percent_off': null}),
      ],
      [
        couponJson(extra: {'amount_off_minor': 100}),
      ],
      [
        couponJson(extra: {'status': 'paused'}),
      ],
      [
        couponJson(extra: {'active': 'yes'}),
      ],
      [
        couponJson(extra: {'locked': null}),
      ],
      [
        couponJson(extra: {'used_count': -1}),
      ],
      [
        couponJson(extra: {'created_at': 'soon'}),
      ],
    ]) {
      test('PAY-05: list rejects payload $bad', () async {
        rpc.response = bad;
        expect(_fail(await repo.list()).code, ErrorCodes.internal);
      });
    }

    test('PAY-05: maps a Postgrest error', () async {
      rpc.error = const PostgrestException(message: 'forbidden');
      expect(_fail(await repo.list()).code, ErrorCodes.forbidden);
    });

    test('PAY-05: maps a transport error to network', () async {
      rpc.error = const SocketException('offline');
      expect(_fail(await repo.list()).code, ErrorCodes.network);
    });
  });

  group('save', () {
    final draft = CouponDraft(
      code: 'SPRING10',
      discount: const PercentDiscount(10),
      active: true,
      courseId: 'c1',
      maxUses: 5,
      expiresAt: DateTime.utc(2026, 12, 31, 22),
    );

    test('PAY-05: sends all eight parameters and returns the id', () async {
      rpc.response = {'ok': true, 'id': 'cp9'};
      expect(_ok(await repo.save(draft)), 'cp9');
      expect(rpc.calls.single.$1, 'teacher_save_coupon');
      expect(rpc.calls.single.$2, {
        'p_id': null,
        'p_code': 'SPRING10',
        'p_course_id': 'c1',
        'p_percent_off': 10,
        'p_amount_off_minor': null,
        'p_max_uses': 5,
        'p_expires_at': '2026-12-31T22:00:00.000Z',
        'p_active': true,
      });
    });

    test('PAY-05: sends explicit nulls and a fixed amount', () async {
      rpc.response = {'ok': true, 'id': 'cp1'};
      await repo.save(
        const CouponDraft(
          id: 'cp1',
          code: 'OFF200',
          discount: FixedDiscount(20000),
          active: false,
        ),
      );
      expect(rpc.calls.single.$2, {
        'p_id': 'cp1',
        'p_code': 'OFF200',
        'p_course_id': null,
        'p_percent_off': null,
        'p_amount_off_minor': 20000,
        'p_max_uses': null,
        'p_expires_at': null,
        'p_active': false,
      });
    });

    test('PAY-05: sends a local expiry as UTC', () async {
      rpc.response = {'ok': true, 'id': 'cp1'};
      await repo.save(
        CouponDraft(
          code: 'LATE',
          discount: const PercentDiscount(5),
          active: true,
          expiresAt: DateTime(2026, 12, 31, 12),
        ),
      );
      expect(
        rpc.calls.single.$2['p_expires_at'],
        DateTime(2026, 12, 31, 12).toUtc().toIso8601String(),
      );
    });

    for (final bad in <Object?>[
      null,
      {'ok': false, 'id': 'x'},
      {'ok': true},
      {'ok': true, 'id': ''},
      {'ok': true, 'id': 5},
    ]) {
      test('PAY-05: save rejects response $bad', () async {
        rpc.response = bad;
        expect(_fail(await repo.save(draft)).code, ErrorCodes.internal);
      });
    }

    for (final code in [
      ErrorCodes.couponCodeTaken,
      ErrorCodes.couponCoversPrice,
      ErrorCodes.couponNotFound,
      ErrorCodes.inUse,
      ErrorCodes.invalidInput,
      ErrorCodes.forbidden,
    ]) {
      test('PAY-05: save keeps the server code $code', () async {
        rpc.error = PostgrestException(message: code);
        expect(_fail(await repo.save(draft)).code, code);
      });
    }

    test('PAY-05: an unknown server message is internal', () async {
      rpc.error = const PostgrestException(message: 'boom');
      expect(_fail(await repo.save(draft)).code, ErrorCodes.internal);
    });
  });
}
