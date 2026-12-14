import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/coupon.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/coupons_tab.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';

import '../../course_builder/builder_fixtures.dart';
import '../coupons_fixtures.dart';

late FakeCouponsRepository repo;
late FakeBuilderRepository courses;

final _today = DateTime(2026, 12, 13);

Future<void> _pump(WidgetTester tester, {required double width}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: CouponsTab(now: () => _today)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, text);
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(Key(key));

TextField _field(WidgetTester tester, String key) =>
    tester.widget<TextField>(_key(key));

void main() {
  setUp(() {
    repo = FakeCouponsRepository()..coupons = [coupon()];
    courses = FakeBuilderRepository();
    registerCouponsFakes(repository: repo, courses: courses);
  });
  tearDown(unregisterCouponsFakes);

  for (final width in [360.0, 1280.0]) {
    group('PAY-05 at ${width.toInt()}', () {
      testWidgets('PAY-05: lists a coupon with its details', (tester) async {
        repo.coupons = [
          coupon(),
          coupon(
            id: 'cp2',
            code: 'OFF200',
            extra: {
              'course_id': null,
              'course_title': null,
              'percent_off': null,
              'amount_off_minor': 20000,
              'max_uses': null,
              'expires_at': null,
              'active': false,
              'status': 'inactive',
            },
          ),
        ];
        await _pump(tester, width: width);
        expect(find.text('SPRING10'), findsOneWidget);
        expect(find.text('10% off'), findsOneWidget);
        expect(find.text('SAT Math'), findsOneWidget);
        expect(find.text('3 of 20 used'), findsOneWidget);
        expect(find.text('Through 31 Dec 2026'), findsOneWidget);
        expect(find.text('Active'), findsOneWidget);
        expect(find.text('OFF200'), findsOneWidget);
        expect(find.text('EGP 200 off'), findsOneWidget);
        expect(find.text('All courses'), findsOneWidget);
        expect(find.text('0 used'), findsNothing);
        expect(find.text('3 used'), findsOneWidget);
        expect(find.text('No expiry'), findsOneWidget);
        expect(find.text('Inactive'), findsOneWidget);
        expect(find.text('Deactivate'), findsOneWidget);
        expect(find.text('Activate'), findsOneWidget);
      });

      testWidgets('PAY-05: shows a skeleton while loading', (tester) async {
        repo.listGate = Completer();
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: CouponsTab()),
          ),
        );
        await tester.pump();
        expect(find.byType(AppSkeleton), findsOneWidget);
        repo.listGate!.complete(const Success(<Coupon>[]));
        await tester.pumpAndSettle();
      });

      testWidgets('PAY-05: an empty list says so', (tester) async {
        repo.coupons = [];
        await _pump(tester, width: width);
        expect(find.text('No coupons yet'), findsOneWidget);
        expect(_key('coupon-new'), findsOneWidget);
      });

      testWidgets('PAY-05: an error can be retried', (tester) async {
        repo.listError = const AppError(ErrorCodes.network);
        await _pump(tester, width: width);
        expect(find.text("Couldn't load coupons"), findsOneWidget);
        repo
          ..listError = null
          ..coupons = [coupon()];
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('SPRING10'), findsOneWidget);
      });

      testWidgets('PAY-05: creates a coupon and refreshes', (tester) async {
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-new'));
        expect(find.text('New coupon'), findsWidgets);
        await _enter(tester, 'coupon-code', ' spring20');
        await _enter(tester, 'coupon-value', '20');
        await _enter(tester, 'coupon-max-uses', '5');
        await _tap(tester, _key('coupon-course'));
        await tester.tap(find.text('EST Math (draft)').last);
        await tester.pumpAndSettle();
        await _tap(tester, _key('coupon-pick-day'));
        await tester.tap(find.text('31'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(
          find.text('Last day: 31 Dec 2026'),
          findsOneWidget,
        );
        final reads = repo.listCalls;
        await _tap(tester, _key('coupon-save'));
        expect(repo.saves, hasLength(1));
        final draft = repo.saves.single;
        expect(draft.id, isNull);
        expect(draft.code, 'SPRING20');
        expect(draft.discount, const PercentDiscount(20));
        expect(draft.courseId, 'c2');
        expect(draft.maxUses, 5);
        expect(draft.expiresAt, couponExpiryInstant(DateTime(2026, 12, 31)));
        expect(draft.active, isTrue);
        expect(find.text('Coupon saved'), findsOneWidget);
        expect(_key('coupon-save'), findsNothing);
        expect(repo.listCalls, reads + 1);
      });

      testWidgets('PAY-05: a fixed amount is sent in piastres', (tester) async {
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-new'));
        await _enter(tester, 'coupon-code', 'off150');
        await _tap(tester, _key('coupon-type-fixed'));
        await _enter(tester, 'coupon-value', '150');
        await _tap(tester, _key('coupon-save'));
        expect(repo.saves.single.discount, const FixedDiscount(15000));
        expect(repo.saves.single.courseId, isNull);
        expect(repo.saves.single.maxUses, isNull);
        expect(repo.saves.single.expiresAt, isNull);
      });

      testWidgets('PAY-05: a barrier tap cannot close the form mid-call', (
        tester,
      ) async {
        final gate = Completer<Result<String>>();
        repo.saveGate = gate;
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-new'));
        await _enter(tester, 'coupon-code', 'off150');
        await _tap(tester, _key('coupon-type-fixed'));
        await _enter(tester, 'coupon-value', '150');
        await tester.ensureVisible(_key('coupon-save'));
        await tester.tap(_key('coupon-save'));
        await tester.pump();
        await tester.tapAt(const Offset(2, 2));
        await tester.pump(const Duration(milliseconds: 500));
        expect(_key('coupon-save'), findsOneWidget);
        gate.complete(const Success('cp-new'));
        await tester.pumpAndSettle();
        expect(_key('coupon-save'), findsNothing);
        expect(find.text('Coupon saved'), findsOneWidget);
      });

      testWidgets('PAY-05: a barrier tap closes an idle form', (tester) async {
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-new'));
        expect(_key('coupon-save'), findsOneWidget);
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
        expect(_key('coupon-save'), findsNothing);
        expect(repo.saves, isEmpty);
      });

      testWidgets('PAY-05: guides the teacher before saving', (tester) async {
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-new'));
        await _enter(tester, 'coupon-code', 'ab');
        await _enter(tester, 'coupon-value', '100');
        await _enter(tester, 'coupon-max-uses', '0');
        await _tap(tester, _key('coupon-save'));
        expect(repo.saves, isEmpty);
        expect(find.text('Use 3 to 32 letters, numbers, - or _.'), findsOne);
        expect(find.text('Enter a whole number from 1 to 99.'), findsOne);
        expect(
          find.text('Enter a whole number above 0, or leave empty.'),
          findsOne,
        );
      });

      testWidgets('PAY-05: the last day can be cleared', (tester) async {
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-edit-cp1'));
        expect(find.text('Last day: 31 Dec 2026'), findsOneWidget);
        await _tap(tester, _key('coupon-clear-day'));
        expect(find.text('Last day: No expiry'), findsOneWidget);
        await _tap(tester, _key('coupon-save'));
        expect(repo.saves.single.expiresAt, isNull);
      });

      testWidgets('PAY-05: editing keeps the code and resends the rest', (
        tester,
      ) async {
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-edit-cp1'));
        expect(find.text('Edit coupon'), findsOneWidget);
        expect(_field(tester, 'coupon-code').enabled, isFalse);
        expect(_field(tester, 'coupon-value').enabled, isTrue);
        expect(_key('coupon-locked-note'), findsNothing);
        await _enter(tester, 'coupon-max-uses', '30');
        await _tap(tester, _key('coupon-save'));
        final draft = repo.saves.single;
        expect(draft.id, 'cp1');
        expect(draft.code, 'SPRING10');
        expect(draft.discount, const PercentDiscount(10));
        expect(draft.courseId, 'c1');
        expect(draft.maxUses, 30);
        expect(draft.expiresAt, coupon().expiresAt);
        expect(draft.active, isTrue);
      });

      testWidgets('PAY-05: a locked coupon cannot change discount or course', (
        tester,
      ) async {
        repo.coupons = [
          coupon(extra: {'locked': true}),
        ];
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-edit-cp1'));
        expect(
          find.text(
            'An order already uses this coupon, so its discount and course '
            "can't change.",
          ),
          findsOneWidget,
        );
        expect(_field(tester, 'coupon-value').enabled, isFalse);
        expect(_field(tester, 'coupon-max-uses').enabled, isTrue);
        final dropdown = tester.widget<DropdownButtonFormField<String>>(
          _key('coupon-course'),
        );
        expect(dropdown.onChanged, isNull);
        await _enter(tester, 'coupon-max-uses', '40');
        await _tap(tester, _key('coupon-save'));
        expect(repo.saves.single.maxUses, 40);
        expect(repo.saves.single.discount, const PercentDiscount(10));
      });

      testWidgets('PAY-05: a stored amount with piastres is resent as is', (
        tester,
      ) async {
        repo.coupons = [
          coupon(
            code: 'OLD CODE',
            extra: {
              'percent_off': null,
              'amount_off_minor': 20050,
              'currency': null,
            },
          ),
        ];
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-edit-cp1'));
        expect(_field(tester, 'coupon-value').controller!.text, '200.50');
        await _tap(tester, _key('coupon-save'));
        expect(repo.saves.single.discount, const FixedDiscount(20050));
        expect(repo.saves.single.code, 'OLD CODE');
      });

      testWidgets('PAY-05: editing the amount sends whole pounds', (
        tester,
      ) async {
        repo.coupons = [
          coupon(extra: {'percent_off': null, 'amount_off_minor': 20050}),
        ];
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-edit-cp1'));
        await _enter(tester, 'coupon-value', '300');
        await _tap(tester, _key('coupon-save'));
        expect(repo.saves.single.discount, const FixedDiscount(30000));
      });

      testWidgets('PAY-05: a coupon made in SQL as 100% can be resaved', (
        tester,
      ) async {
        repo.coupons = [
          coupon(extra: {'percent_off': 100, 'active': false}),
        ];
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-edit-cp1'));
        await _tap(tester, _key('coupon-save'));
        expect(repo.saves.single.discount, const PercentDiscount(100));
        expect(repo.saves.single.active, isFalse);
      });

      for (final entry in {
        ErrorCodes.couponCodeTaken:
            'That code is already used by another coupon.',
        ErrorCodes.couponCoversPrice:
            'This discount covers the whole price. Use a smaller discount, or '
            'give free access with an activation code.',
        ErrorCodes.inUse:
            'An order already uses this coupon, so its discount and course '
            "can't change.",
        ErrorCodes.couponNotFound: 'This coupon no longer exists.',
        ErrorCodes.network: 'Check your connection and try again.',
        ErrorCodes.internal: 'Something went wrong on our side. Try again.',
      }.entries) {
        testWidgets('PAY-05: shows ${entry.key} inside the dialog', (
          tester,
        ) async {
          repo.saveResult = Failure(AppError(entry.key));
          await _pump(tester, width: width);
          await _tap(tester, _key('coupon-new'));
          await _enter(tester, 'coupon-code', 'spring20');
          await _enter(tester, 'coupon-value', '20');
          await _tap(tester, _key('coupon-save'));
          expect(
            find.descendant(
              of: _key('coupon-form-error'),
              matching: find.text(entry.value),
            ),
            findsOneWidget,
          );
          // The dialog stays open and keeps what was typed.
          expect(_field(tester, 'coupon-code').controller!.text, 'SPRING20');
          expect(_field(tester, 'coupon-value').controller!.text, '20');
          expect(find.text('Coupon saved'), findsNothing);
        });
      }

      testWidgets('PAY-05: a failed course list shows a retry', (tester) async {
        courses.courses = const Failure(AppError(ErrorCodes.network));
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-new'));
        expect(find.text("Couldn't load the courses."), findsOneWidget);
        await _enter(tester, 'coupon-code', 'spring20');
        await _enter(tester, 'coupon-value', '20');
        final save = find.descendant(
          of: _key('coupon-save'),
          matching: find.byType(FilledButton),
        );
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        courses.courses = Success(builderCourses);
        await _tap(tester, find.text('Try again').last);
        expect(find.text("Couldn't load the courses."), findsNothing);
        expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      });

      testWidgets('PAY-05: cancelling the form saves nothing', (tester) async {
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-new'));
        await _tap(tester, find.text('Cancel'));
        expect(repo.saves, isEmpty);
        expect(_key('coupon-save'), findsNothing);
      });

      testWidgets('PAY-05: deactivate asks first and then saves', (
        tester,
      ) async {
        repo.coupons = [
          coupon(code: 'OLD CODE'),
        ];
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-toggle-cp1'));
        expect(
          find.text(
            "New requests can't use it. Requests already sent keep their "
            'price.',
          ),
          findsOneWidget,
        );
        expect(repo.saves, isEmpty);
        await _tap(tester, _key('coupon-deactivate-confirm'));
        final draft = repo.saves.single;
        expect(draft.id, 'cp1');
        expect(draft.code, 'OLD CODE');
        expect(draft.active, isFalse);
        expect(draft.discount, const PercentDiscount(10));
        expect(draft.expiresAt, coupon().expiresAt);
      });

      testWidgets('PAY-05: cancelling the confirmation saves nothing', (
        tester,
      ) async {
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-toggle-cp1'));
        await _tap(tester, find.text('Cancel'));
        expect(repo.saves, isEmpty);
      });

      testWidgets('PAY-05: activate saves without asking', (tester) async {
        repo.coupons = [
          coupon(extra: {'active': false, 'status': 'inactive'}),
        ];
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-toggle-cp1'));
        expect(repo.saves.single.active, isTrue);
        expect(find.text('Deactivate this coupon?'), findsNothing);
      });

      testWidgets('PAY-05: a failed activation shows the reason', (
        tester,
      ) async {
        repo
          ..coupons = [
            coupon(extra: {'active': false, 'status': 'inactive'}),
          ]
          ..saveResult = const Failure(AppError(ErrorCodes.couponCoversPrice));
        await _pump(tester, width: width);
        await _tap(tester, _key('coupon-toggle-cp1'));
        expect(find.textContaining('covers the whole price'), findsOneWidget);
        expect(find.text('Inactive'), findsOneWidget);
      });
    });
  }
}
