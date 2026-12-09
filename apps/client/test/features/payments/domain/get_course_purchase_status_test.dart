import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_enrollment.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/payments/data/models/order_model.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/purchase_status.dart';
import 'package:sat_east_client/features/payments/domain/repositories/payments_repository.dart';
import 'package:sat_east_client/features/payments/domain/usecases/get_course_purchase_status.dart';

import '../payments_fixtures.dart';

class _Payments extends Mock implements PaymentsRepository {}

class _Auth extends Mock implements AuthRepository {}

void main() {
  late _Payments payments;
  late _Auth auth;
  late GetCoursePurchaseStatus useCase;

  Order order(String status, {String id = 'o', String course = 'course-1'}) =>
      orderFromJson(orderJson(status: status, id: id, courseId: course));

  MyEnrollment enrollment(String courseId, {bool expired = false}) =>
      MyEnrollment(
        courseId: courseId,
        courseTitle: 'T',
        targetTestDate: null,
        expiresAt: DateTime.utc(2027),
        isExpired: expired,
      );

  void stub({List<MyEnrollment> enrollments = const [], List<Order>? orders}) {
    when(
      () => auth.listMyEnrollments(),
    ).thenAnswer((_) async => Success(enrollments));
    when(
      () => payments.getMyOrders(courseId: any(named: 'courseId')),
    ).thenAnswer((_) async => Success(orders ?? const []));
  }

  setUp(() {
    payments = _Payments();
    auth = _Auth();
    useCase = GetCoursePurchaseStatus(payments, auth);
  });

  Future<PurchaseStatus> run() async =>
      ((await useCase('course-1')) as Success<PurchaseStatus>).value;

  test('PAY-02: an enrolment is enrolled and skips the orders call', () async {
    stub(enrollments: [enrollment('other'), enrollment('course-1')]);

    expect(await run(), const PurchaseEnrolled());
    verifyNever(() => payments.getMyOrders(courseId: any(named: 'courseId')));
  });

  test('PAY-02: an expired enrolment and no order is none', () async {
    stub(enrollments: [enrollment('course-1', expired: true)]);

    expect(await run(), const PurchaseNone());
  });

  test('PAY-02: an expired enrolment with an open order uses it', () async {
    final o = order('under_review');
    stub(enrollments: [enrollment('course-1', expired: true)], orders: [o]);

    expect(await run(), PurchaseUnderReview(o));
  });

  test('PAY-02: no enrolment and no orders is none', () async {
    stub();

    expect(await run(), const PurchaseNone());
  });

  test('PAY-02: awaiting_payment', () async {
    final o = order('awaiting_payment');
    stub(orders: [o]);

    expect(await run(), PurchaseAwaitingPayment(o));
  });

  test('PAY-02: under_review', () async {
    final o = order('under_review');
    stub(orders: [o]);

    expect(await run(), PurchaseUnderReview(o));
  });

  test('PAY-02: rejected', () async {
    final o = order('rejected');
    stub(orders: [o]);

    expect(await run(), PurchaseRejected(o));
  });

  for (final status in ['expired', 'cancelled', 'refunded', 'approved']) {
    test('PAY-02: a $status order alone is none', () async {
      stub(orders: [order(status)]);

      expect(await run(), const PurchaseNone());
    });
  }

  test('PAY-02: the open order wins over older closed ones', () async {
    final open = order('under_review', id: 'new');
    stub(
      orders: [
        open,
        order('expired', id: 'old'),
      ],
    );

    expect(await run(), PurchaseUnderReview(open));
  });

  test('PAY-02: orders for another course are ignored', () async {
    stub(orders: [order('awaiting_payment', course: 'other')]);

    expect(await run(), const PurchaseNone());
  });

  test('PAY-02: an enrollments failure is returned', () async {
    when(
      () => auth.listMyEnrollments(),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));

    final result = await useCase('course-1');

    expect((result as Failure<PurchaseStatus>).error.code, ErrorCodes.network);
  });

  test('PAY-02: an orders failure is returned', () async {
    when(
      () => auth.listMyEnrollments(),
    ).thenAnswer((_) async => const Success(<MyEnrollment>[]));
    when(
      () => payments.getMyOrders(courseId: any(named: 'courseId')),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.rateLimited)));

    final result = await useCase('course-1');

    expect(
      (result as Failure<PurchaseStatus>).error.code,
      ErrorCodes.rateLimited,
    );
  });
}
