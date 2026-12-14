import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupon_form_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupon_form_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupons_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupons_state.dart';

import '../../course_builder/builder_fixtures.dart';
import '../coupons_fixtures.dart';

const _draft = CouponDraft(
  code: 'SPRING10',
  discount: PercentDiscount(10),
  active: true,
);

void main() {
  group('CouponsCubit', () {
    late FakeCouponsRepository repo;
    setUp(() => repo = FakeCouponsRepository());

    test('PAY-05: starts loading', () {
      expect(CouponsCubit(repo).state.phase, CouponsPhase.loading);
    });

    test('PAY-05: load shows the coupons', () async {
      repo.coupons = [coupon(), coupon(id: 'cp2', code: 'B')];
      final cubit = CouponsCubit(repo);
      await cubit.load();
      expect(cubit.state.phase, CouponsPhase.loaded);
      expect(cubit.state.coupons, hasLength(2));
      await cubit.close();
    });

    test('PAY-05: load failure is an error with the code', () async {
      repo.listError = const AppError(ErrorCodes.network);
      final cubit = CouponsCubit(repo);
      await cubit.load();
      expect(cubit.state.phase, CouponsPhase.error);
      expect(cubit.state.error?.code, ErrorCodes.network);
      await cubit.close();
    });

    test('PAY-05: load after an error shows the loading state again', () async {
      repo.listError = const AppError(ErrorCodes.network);
      final cubit = CouponsCubit(repo);
      await cubit.load();
      repo
        ..listError = null
        ..coupons = [coupon()];
      final phases = <CouponsPhase>[];
      final sub = cubit.stream.listen((s) => phases.add(s.phase));
      await cubit.load();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(phases, [CouponsPhase.loading, CouponsPhase.loaded]);
      await cubit.close();
    });

    test('PAY-05: refresh keeps the list while it reads', () async {
      repo.coupons = [coupon()];
      final cubit = CouponsCubit(repo);
      await cubit.load();
      repo
        ..coupons = [coupon(), coupon(id: 'cp2', code: 'B')]
        ..listGate = Completer();
      final done = cubit.refresh();
      expect(cubit.state.phase, CouponsPhase.loaded);
      expect(cubit.state.coupons, hasLength(1));
      repo.listGate!.complete(Success(repo.coupons));
      await done;
      expect(cubit.state.coupons, hasLength(2));
      await cubit.close();
    });

    test('PAY-05: a failed refresh keeps the list', () async {
      repo.coupons = [coupon()];
      final cubit = CouponsCubit(repo);
      await cubit.load();
      repo.listError = const AppError(ErrorCodes.network);
      await cubit.refresh();
      expect(cubit.state.phase, CouponsPhase.loaded);
      expect(cubit.state.coupons, hasLength(1));
      await cubit.close();
    });

    test('PAY-05: a stale load is dropped', () async {
      final first = Completer<Result<List<Coupon>>>();
      repo.listGate = first;
      final cubit = CouponsCubit(repo);
      final stale = cubit.load();
      repo
        ..listGate = null
        ..coupons = [coupon(id: 'new', code: 'NEW')];
      await cubit.load();
      first.complete(Success([coupon(id: 'old', code: 'OLD')]));
      await stale;
      expect(cubit.state.coupons.single.id, 'new');
      await cubit.close();
    });

    test('PAY-05: nothing is emitted after close', () async {
      final gate = Completer<Result<List<Coupon>>>();
      repo.listGate = gate;
      final cubit = CouponsCubit(repo);
      final pending = cubit.load();
      await cubit.close();
      gate.complete(Success([coupon()]));
      await pending;
      expect(cubit.state.phase, CouponsPhase.loading);
    });

    group('setActive', () {
      test(
        'PAY-05: saves the same coupon with the new flag, then refreshes',
        () async {
          final source = coupon(extra: {'active': true});
          repo.coupons = [source];
          final cubit = CouponsCubit(repo);
          await cubit.load();
          final reads = repo.listCalls;
          repo.coupons = [
            coupon(extra: {'active': false, 'status': 'inactive'}),
          ];
          await cubit.setActive(source, active: false);
          expect(repo.saves.single, source.toDraft(active: false));
          expect(repo.listCalls, reads + 1);
          expect(cubit.state.coupons.single.active, isFalse);
          expect(cubit.state.busyId, isNull);
          expect(cubit.state.actionError, isNull);
          await cubit.close();
        },
      );

      test('PAY-05: marks the coupon busy while it saves', () async {
        final source = coupon();
        repo
          ..coupons = [source]
          ..saveGate = Completer();
        final cubit = CouponsCubit(repo);
        await cubit.load();
        final done = cubit.setActive(source, active: false);
        expect(cubit.state.busyId, 'cp1');
        repo.saveGate!.complete(const Success('cp1'));
        await done;
        expect(cubit.state.busyId, isNull);
        await cubit.close();
      });

      test('PAY-05: ignores a second call while one runs', () async {
        final source = coupon();
        repo
          ..coupons = [source]
          ..saveGate = Completer();
        final cubit = CouponsCubit(repo);
        await cubit.load();
        final first = cubit.setActive(source, active: false);
        await cubit.setActive(source, active: false);
        repo.saveGate!.complete(const Success('cp1'));
        await first;
        expect(repo.saves, hasLength(1));
        await cubit.close();
      });

      test('PAY-05: a failure keeps the list and sets actionError', () async {
        final source = coupon(extra: {'active': false, 'status': 'inactive'});
        repo
          ..coupons = [source]
          ..saveResult = const Failure(AppError(ErrorCodes.couponCoversPrice));
        final cubit = CouponsCubit(repo);
        await cubit.load();
        await cubit.setActive(source, active: true);
        expect(cubit.state.phase, CouponsPhase.loaded);
        expect(cubit.state.coupons, [source]);
        expect(cubit.state.busyId, isNull);
        expect(cubit.state.actionError?.code, ErrorCodes.couponCoversPrice);
        await cubit.close();
      });

      test('PAY-05: the next action clears the old actionError', () async {
        final source = coupon();
        repo
          ..coupons = [source]
          ..saveResult = const Failure(AppError(ErrorCodes.network));
        final cubit = CouponsCubit(repo);
        await cubit.load();
        await cubit.setActive(source, active: false);
        repo.saveResult = const Success('cp1');
        await cubit.setActive(source, active: false);
        expect(cubit.state.actionError, isNull);
        await cubit.close();
      });
    });
  });

  group('CouponFormCubit', () {
    late FakeCouponsRepository repo;
    late FakeBuilderRepository courses;
    setUp(() {
      repo = FakeCouponsRepository();
      courses = FakeBuilderRepository();
    });

    test('PAY-05: loadCourses lists every course, drafts included', () async {
      final cubit = CouponFormCubit(repo, courses);
      expect(cubit.state.coursesPhase, FormCoursesPhase.loading);
      await cubit.loadCourses();
      expect(cubit.state.coursesPhase, FormCoursesPhase.loaded);
      expect(cubit.state.courses, builderCourses);
      await cubit.close();
    });

    test('PAY-05: loadCourses failure keeps the code and can retry', () async {
      courses.courses = const Failure(AppError(ErrorCodes.network));
      final cubit = CouponFormCubit(repo, courses);
      await cubit.loadCourses();
      expect(cubit.state.coursesPhase, FormCoursesPhase.error);
      expect(cubit.state.coursesError?.code, ErrorCodes.network);
      courses.courses = Success(builderCourses);
      await cubit.loadCourses();
      expect(cubit.state.coursesPhase, FormCoursesPhase.loaded);
      expect(cubit.state.coursesError, isNull);
      await cubit.close();
    });

    blocTest<CouponFormCubit, CouponFormState>(
      'PAY-05: save marks saving, then saved',
      build: () => CouponFormCubit(repo, courses),
      act: (cubit) => cubit.save(_draft),
      verify: (cubit) {
        expect(repo.saves.single, _draft);
        expect(cubit.state.saved, isTrue);
        expect(cubit.state.saving, isFalse);
        expect(cubit.state.error, isNull);
      },
      expect: () => [
        isA<CouponFormState>().having((s) => s.saving, 'saving', isTrue),
        isA<CouponFormState>()
            .having((s) => s.saving, 'saving', isFalse)
            .having((s) => s.saved, 'saved', isTrue),
      ],
    );

    test('PAY-05: save failure keeps the server code', () async {
      repo.saveResult = const Failure(AppError(ErrorCodes.couponCodeTaken));
      final cubit = CouponFormCubit(repo, courses);
      await cubit.save(_draft);
      expect(cubit.state.saved, isFalse);
      expect(cubit.state.saving, isFalse);
      expect(cubit.state.error?.code, ErrorCodes.couponCodeTaken);
      await cubit.close();
    });

    test('PAY-05: a new save clears the old error', () async {
      repo.saveResult = const Failure(AppError(ErrorCodes.network));
      final cubit = CouponFormCubit(repo, courses);
      await cubit.save(_draft);
      repo.saveResult = const Success('x');
      final states = <CouponFormState>[];
      final sub = cubit.stream.listen(states.add);
      await cubit.save(_draft);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(states.first.error, isNull);
      expect(cubit.state.saved, isTrue);
      await cubit.close();
    });

    test('PAY-05: ignores save while saving', () async {
      repo.saveGate = Completer();
      final cubit = CouponFormCubit(repo, courses);
      final first = cubit.save(_draft);
      await cubit.save(_draft);
      repo.saveGate!.complete(const Success('x'));
      await first;
      expect(repo.saves, hasLength(1));
      await cubit.close();
    });

    test('PAY-05: nothing is emitted after close', () async {
      repo.saveGate = Completer();
      final cubit = CouponFormCubit(repo, courses);
      final pending = cubit.save(_draft);
      await cubit.close();
      repo.saveGate!.complete(const Success('x'));
      await pending;
      expect(cubit.state.saved, isFalse);
    });
  });
}
