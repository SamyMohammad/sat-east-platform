import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/course_page.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:sat_east_client/features/payments/data/models/order_model.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/entities/purchase_status.dart';
import 'package:sat_east_client/features/payments/domain/payment_limits.dart';
import 'package:sat_east_client/features/payments/domain/repositories/payments_repository.dart';
import 'package:sat_east_client/features/payments/domain/usecases/get_course_purchase_status.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';

import '../payments_fixtures.dart';

class _Catalogue extends Mock implements CatalogueRepository {}

class _Payments extends Mock implements PaymentsRepository {}

class _Status extends Mock implements GetCoursePurchaseStatus {}

class _Picker extends Mock implements FilePickerService {}

void main() {
  const course = CoursePage(
    id: 'course-1',
    slug: 'sat-math',
    title: 'SAT Math',
    description: null,
    price: Price(currency: 'EGP', amountMinor: 150000),
    units: [],
  );
  final now = DateTime(2026, 12, 9, 15);
  final testDate = DateTime(2027, 3, 15);

  late _Catalogue catalogue;
  late _Payments payments;
  late _Status status;
  late _Picker picker;

  Order order(String s, {String id = 'order-1'}) =>
      orderFromJson(orderJson(status: s, id: id));

  Order createdOrder() => orderFromJson({
    ...orderJson(method: 'wallet'),
    'receiver': {'number': '0100', 'provider': 'V', 'receiver_name': 'Amr'},
  });

  CheckoutCubit build() => CheckoutCubit(
    catalogue: catalogue,
    payments: payments,
    purchaseStatus: status,
    filePicker: picker,
    now: () => now,
  );

  void stubStatus(PurchaseStatus s) =>
      when(() => status('course-1')).thenAnswer((_) async => Success(s));

  void stubOrders(List<Order> orders) => when(
    () => payments.getMyOrders(courseId: 'course-1'),
  ).thenAnswer((_) async => Success(orders));

  void stubRefundWindow(Result<int> result) => when(
    () => payments.getRefundWindowHours(),
  ).thenAnswer((_) async => result);

  setUpAll(() {
    registerFallbackValue(PaymentMethod.instapay);
    registerFallbackValue(PaymentEmailEvent.requested);
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(image());
  });

  setUp(() {
    catalogue = _Catalogue();
    payments = _Payments();
    status = _Status();
    picker = _Picker();
    when(
      () => catalogue.getCoursePage('sat-math'),
    ).thenAnswer((_) async => const Success(course));
    stubOrders(const []);
    stubRefundWindow(const Failure(AppError(ErrorCodes.network)));
    when(
      () => payments.notifyPayment(any(), any()),
    ).thenAnswer((_) async => const Success(null));
  });

  CheckoutChoose choose({
    CheckoutNotice? notice,
    bool submitting = false,
    AppError? error,
    int? refundWindowHours,
  }) => CheckoutChoose(
    course: course,
    price: course.price!,
    notice: notice,
    refundWindowHours: refundWindowHours,
    isSubmitting: submitting,
    actionError: error,
  );

  group('load', () {
    blocTest<CheckoutCubit, CheckoutState>(
      'PAY-11: choose carries the refund window hours',
      build: () {
        stubStatus(const PurchaseNone());
        stubRefundWindow(const Success(24));
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [const CheckoutLoading(), choose(refundWindowHours: 24)],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'PAY-11: a failed refund window read gives null, not an error',
      build: () {
        stubStatus(const PurchaseNone());
        stubRefundWindow(const Failure(AppError(ErrorCodes.internal)));
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [const CheckoutLoading(), choose()],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'none and no history -> choose without a notice',
      build: () {
        stubStatus(const PurchaseNone());
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [const CheckoutLoading(), choose()],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'none and latest order expired -> notice previousExpired',
      build: () {
        stubStatus(const PurchaseNone());
        stubOrders([order('expired'), order('cancelled', id: 'o0')]);
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [
        const CheckoutLoading(),
        choose(notice: CheckoutNotice.previousExpired),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'none and latest order cancelled -> notice previousCancelled',
      build: () {
        stubStatus(const PurchaseNone());
        stubOrders([order('cancelled')]);
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [
        const CheckoutLoading(),
        choose(notice: CheckoutNotice.previousCancelled),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'history read fails -> choose without a notice',
      build: () {
        stubStatus(const PurchaseNone());
        when(
          () => payments.getMyOrders(courseId: 'course-1'),
        ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [const CheckoutLoading(), choose()],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'course without a price -> failed price_unavailable',
      build: () {
        when(() => catalogue.getCoursePage('sat-math')).thenAnswer(
          (_) async => const Success(
            CoursePage(
              id: 'course-1',
              slug: 'sat-math',
              title: 'SAT Math',
              description: null,
              price: null,
              units: [],
            ),
          ),
        );
        stubStatus(const PurchaseNone());
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [
        const CheckoutLoading(),
        const CheckoutFailed(AppError(ErrorCodes.priceUnavailable)),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'awaiting payment -> awaiting state with the receiver',
      build: () {
        stubStatus(PurchaseAwaitingPayment(order('awaiting_payment')));
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [
        const CheckoutLoading(),
        isA<CheckoutAwaitingPayment>()
            .having((s) => s.order.id, 'order', 'order-1')
            .having((s) => s.receiver.receiverName, 'receiver', 'Amr'),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'awaiting order without receiver -> failed internal',
      build: () {
        stubStatus(
          PurchaseAwaitingPayment(orderFromJson(orderJson(receiver: null))),
        );
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [
        const CheckoutLoading(),
        const CheckoutFailed(AppError(ErrorCodes.internal)),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'under review',
      build: () {
        stubStatus(PurchaseUnderReview(order('under_review')));
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [const CheckoutLoading(), isA<CheckoutUnderReview>()],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'rejected',
      build: () {
        stubStatus(PurchaseRejected(order('rejected')));
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [const CheckoutLoading(), isA<CheckoutRejected>()],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'enrolled',
      build: () {
        stubStatus(const PurchaseEnrolled());
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [const CheckoutLoading(), const CheckoutEnrolled(course)],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'course page fails -> failed',
      build: () {
        when(() => catalogue.getCoursePage('sat-math')).thenAnswer(
          (_) async => const Failure(AppError(ErrorCodes.courseNotFound)),
        );
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [
        const CheckoutLoading(),
        const CheckoutFailed(AppError(ErrorCodes.courseNotFound)),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'purchase status fails -> failed',
      build: () {
        when(
          () => status('course-1'),
        ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
        return build();
      },
      act: (c) => c.load('sat-math'),
      expect: () => [
        const CheckoutLoading(),
        const CheckoutFailed(AppError(ErrorCodes.network)),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'closing mid-load does not emit afterwards',
      build: () {
        stubStatus(const PurchaseNone());
        return build();
      },
      act: (c) async {
        final f = c.load('sat-math');
        await c.close();
        await f;
      },
      expect: () => [const CheckoutLoading()],
    );
  });

  group('createOrder', () {
    Future<void> toChoose(CheckoutCubit c) async {
      stubStatus(const PurchaseNone());
      await c.load('sat-math');
    }

    blocTest<CheckoutCubit, CheckoutState>(
      'success -> awaiting payment, coupon trimmed',
      build: () {
        when(
          () => payments.createOrder(
            courseId: any(named: 'courseId'),
            method: any(named: 'method'),
            testDate: any(named: 'testDate'),
            couponCode: any(named: 'couponCode'),
          ),
        ).thenAnswer((_) async => Success(createdOrder()));
        return build();
      },
      act: (c) async {
        await toChoose(c);
        await c.createOrder(PaymentMethod.wallet, testDate, coupon: ' SAVE ');
      },
      skip: 2,
      expect: () => [
        choose(submitting: true),
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.receiver.receiverName,
          'receiver',
          'Amr',
        ),
      ],
      verify: (_) => verify(
        () => payments.createOrder(
          courseId: 'course-1',
          method: PaymentMethod.wallet,
          testDate: testDate,
          couponCode: 'SAVE',
        ),
      ).called(1),
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'blank coupon is sent as null',
      build: () {
        when(
          () => payments.createOrder(
            courseId: any(named: 'courseId'),
            method: any(named: 'method'),
            testDate: any(named: 'testDate'),
            couponCode: any(named: 'couponCode'),
          ),
        ).thenAnswer((_) async => Success(createdOrder()));
        return build();
      },
      act: (c) async {
        await toChoose(c);
        await c.createOrder(PaymentMethod.wallet, testDate, coupon: '  ');
      },
      verify: (_) => verify(
        () => payments.createOrder(
          courseId: 'course-1',
          method: PaymentMethod.wallet,
          testDate: testDate,
        ),
      ).called(1),
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'server failure keeps choose with actionError',
      build: () {
        when(
          () => payments.createOrder(
            courseId: any(named: 'courseId'),
            method: any(named: 'method'),
            testDate: any(named: 'testDate'),
            couponCode: any(named: 'couponCode'),
          ),
        ).thenAnswer(
          (_) async => const Failure(AppError(ErrorCodes.invalidCoupon)),
        );
        return build();
      },
      act: (c) async {
        await toChoose(c);
        await c.createOrder(PaymentMethod.instapay, testDate, coupon: 'x');
      },
      skip: 2,
      expect: () => [
        choose(submitting: true),
        choose(error: const AppError(ErrorCodes.invalidCoupon)),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'order_open_exists reloads the server state',
      build: () {
        when(
          () => payments.createOrder(
            courseId: any(named: 'courseId'),
            method: any(named: 'method'),
            testDate: any(named: 'testDate'),
            couponCode: any(named: 'couponCode'),
          ),
        ).thenAnswer(
          (_) async => const Failure(AppError(ErrorCodes.orderOpenExists)),
        );
        return build();
      },
      act: (c) async {
        await toChoose(c);
        stubStatus(PurchaseUnderReview(order('under_review')));
        await c.createOrder(PaymentMethod.instapay, testDate);
      },
      skip: 2,
      expect: () => [choose(submitting: true), isA<CheckoutUnderReview>()],
    );

    for (final bad in [DateTime(2026, 12, 7), DateTime(2028, 6, 30)]) {
      blocTest<CheckoutCubit, CheckoutState>(
        'date $bad outside the range -> invalid_input, repo not called',
        build: build,
        act: (c) async {
          await toChoose(c);
          await c.createOrder(PaymentMethod.instapay, bad);
        },
        skip: 2,
        expect: () => [choose(error: const AppError(ErrorCodes.invalidInput))],
        verify: (_) => verifyNever(
          () => payments.createOrder(
            courseId: any(named: 'courseId'),
            method: any(named: 'method'),
            testDate: any(named: 'testDate'),
            couponCode: any(named: 'couponCode'),
          ),
        ),
      );
    }

    blocTest<CheckoutCubit, CheckoutState>(
      'yesterday and the last allowed day are accepted',
      build: () {
        when(
          () => payments.createOrder(
            courseId: any(named: 'courseId'),
            method: any(named: 'method'),
            testDate: any(named: 'testDate'),
            couponCode: any(named: 'couponCode'),
          ),
        ).thenAnswer((_) async => Success(createdOrder()));
        return build();
      },
      act: (c) async {
        await toChoose(c);
        await c.createOrder(PaymentMethod.wallet, DateTime(2026, 12, 8));
        c.emit(choose());
        await c.createOrder(
          PaymentMethod.wallet,
          DateTime(2026, 12, 9 + PaymentLimits.testDateMaxDaysDefault),
        );
      },
      verify: (_) => verify(
        () => payments.createOrder(
          courseId: any(named: 'courseId'),
          method: any(named: 'method'),
          testDate: any(named: 'testDate'),
          couponCode: any(named: 'couponCode'),
        ),
      ).called(2),
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'ignored outside the choose state',
      build: build,
      act: (c) => c.createOrder(PaymentMethod.wallet, testDate),
      expect: () => <CheckoutState>[],
    );
  });

  group('cancelOrder', () {
    Future<void> toAwaiting(CheckoutCubit c) async {
      stubStatus(PurchaseAwaitingPayment(order('awaiting_payment')));
      await c.load('sat-math');
    }

    blocTest<CheckoutCubit, CheckoutState>(
      'success -> choose with the cancelled notice',
      build: () {
        when(
          () => payments.cancelOrder('order-1'),
        ).thenAnswer((_) async => const Success(null));
        return build();
      },
      act: (c) async {
        await toAwaiting(c);
        stubStatus(const PurchaseNone());
        stubOrders([order('cancelled')]);
        await c.cancelOrder();
      },
      skip: 2,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.isSubmitting,
          'submitting',
          true,
        ),
        choose(notice: CheckoutNotice.previousCancelled),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'failure keeps the order with actionError',
      build: () {
        when(
          () => payments.cancelOrder('order-1'),
        ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
        return build();
      },
      act: (c) async {
        await toAwaiting(c);
        await c.cancelOrder();
      },
      skip: 2,
      expect: () => [
        isA<CheckoutAwaitingPayment>(),
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.actionError?.code,
          'error',
          ErrorCodes.network,
        ),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'order_not_open reloads (proof was sent elsewhere)',
      build: () {
        when(() => payments.cancelOrder('order-1')).thenAnswer(
          (_) async => const Failure(AppError(ErrorCodes.orderNotOpen)),
        );
        return build();
      },
      act: (c) async {
        await toAwaiting(c);
        stubStatus(PurchaseUnderReview(order('under_review')));
        await c.cancelOrder();
      },
      skip: 2,
      expect: () => [
        isA<CheckoutAwaitingPayment>(),
        isA<CheckoutUnderReview>(),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'ignored outside awaiting payment',
      build: () {
        stubStatus(PurchaseUnderReview(order('under_review')));
        return build();
      },
      act: (c) async {
        await c.load('sat-math');
        await c.cancelOrder();
      },
      skip: 2,
      expect: () => <CheckoutState>[],
      verify: (_) => verifyNever(() => payments.cancelOrder(any())),
    );
  });

  group('pickProof', () {
    blocTest<CheckoutCubit, CheckoutState>(
      'success stores the draft',
      build: () {
        stubStatus(PurchaseAwaitingPayment(order('awaiting_payment')));
        when(
          () => picker.pickImage(),
        ).thenAnswer((_) async => Success(image()));
        return build();
      },
      act: (c) async {
        await c.load('sat-math');
        await c.pickProof();
      },
      skip: 2,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.proofDraft.image?.name,
          'image',
          'proof.png',
        ),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'cancelled picker changes nothing',
      build: () {
        stubStatus(PurchaseRejected(order('rejected')));
        when(() => picker.pickImage()).thenAnswer(
          (_) async => const Failure(AppError(ErrorCodes.cancelled)),
        );
        return build();
      },
      act: (c) async {
        await c.load('sat-math');
        await c.pickProof();
      },
      skip: 2,
      expect: () => <CheckoutState>[],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'invalid file type -> actionError',
      build: () {
        stubStatus(PurchaseRejected(order('rejected')));
        when(() => picker.pickImage()).thenAnswer(
          (_) async => const Failure(AppError(ErrorCodes.invalidFileType)),
        );
        return build();
      },
      act: (c) async {
        await c.load('sat-math');
        await c.pickProof();
      },
      skip: 2,
      expect: () => [
        isA<CheckoutRejected>().having(
          (s) => s.actionError?.code,
          'error',
          ErrorCodes.invalidFileType,
        ),
      ],
    );
  });

  group('submitProof', () {
    void stubSubmit(Result<void> result) => when(
      () => payments.submitProof(
        orderId: any(named: 'orderId'),
        reference: any(named: 'reference'),
        sender: any(named: 'sender'),
        proof: any(named: 'proof'),
      ),
    ).thenAnswer((_) async => result);

    void verifyNoSubmit() => verifyNever(
      () => payments.submitProof(
        orderId: any(named: 'orderId'),
        reference: any(named: 'reference'),
        sender: any(named: 'sender'),
        proof: any(named: 'proof'),
      ),
    );

    Future<void> ready(CheckoutCubit c, {String s = 'awaiting_payment'}) async {
      stubStatus(
        s == 'rejected'
            ? PurchaseRejected(order(s))
            : PurchaseAwaitingPayment(order(s)),
      );
      when(() => picker.pickImage()).thenAnswer((_) async => Success(image()));
      await c.load('sat-math');
      await c.pickProof();
    }

    blocTest<CheckoutCubit, CheckoutState>(
      'success -> under review, values trimmed',
      build: () {
        stubSubmit(const Success(null));
        return build();
      },
      act: (c) async {
        await ready(c);
        stubStatus(PurchaseUnderReview(order('under_review')));
        await c.submitProof('  REF1234 ', ' 0100 ');
      },
      skip: 3,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.isSubmitting,
          'submitting',
          true,
        ),
        isA<CheckoutUnderReview>(),
      ],
      verify: (_) => verify(
        () => payments.submitProof(
          orderId: 'order-1',
          reference: 'REF1234',
          sender: '0100',
          proof: any(named: 'proof'),
        ),
      ).called(1),
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'rejected order can resubmit',
      build: () {
        stubSubmit(const Success(null));
        return build();
      },
      act: (c) async {
        await ready(c, s: 'rejected');
        stubStatus(PurchaseUnderReview(order('under_review')));
        await c.submitProof('REF1234', '0100');
      },
      skip: 3,
      expect: () => [isA<CheckoutRejected>(), isA<CheckoutUnderReview>()],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'PAY-12: success notifies the teacher once',
      build: () {
        stubSubmit(const Success(null));
        return build();
      },
      act: (c) async {
        await ready(c);
        stubStatus(PurchaseUnderReview(order('under_review')));
        await c.submitProof('REF1234', '0100');
      },
      verify: (_) => verify(
        () => payments.notifyPayment('order-1', PaymentEmailEvent.requested),
      ).called(1),
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'PAY-12: a failed email does not change the outcome',
      build: () {
        stubSubmit(const Success(null));
        when(
          () => payments.notifyPayment(any(), any()),
        ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.internal)));
        return build();
      },
      act: (c) async {
        await ready(c);
        stubStatus(PurchaseUnderReview(order('under_review')));
        await c.submitProof('REF1234', '0100');
      },
      skip: 3,
      expect: () => [
        isA<CheckoutAwaitingPayment>(),
        isA<CheckoutUnderReview>(),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'PAY-12: a failed submit sends no email',
      build: () {
        stubSubmit(const Failure(AppError(ErrorCodes.duplicateReference)));
        return build();
      },
      act: (c) async {
        await ready(c);
        await c.submitProof('REF1234', '0100');
      },
      verify: (_) => verifyNever(() => payments.notifyPayment(any(), any())),
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'server failure keeps the form and the draft',
      build: () {
        stubSubmit(const Failure(AppError(ErrorCodes.duplicateReference)));
        return build();
      },
      act: (c) async {
        await ready(c);
        await c.submitProof('REF1234', '0100');
      },
      skip: 3,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.isSubmitting,
          'submitting',
          true,
        ),
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.actionError?.code,
          'error',
          ErrorCodes.duplicateReference,
        ),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'order_expired reloads the server state',
      build: () {
        stubSubmit(const Failure(AppError(ErrorCodes.orderExpired)));
        return build();
      },
      act: (c) async {
        await ready(c);
        stubStatus(const PurchaseNone());
        stubOrders([order('expired')]);
        await c.submitProof('REF1234', '0100');
      },
      skip: 4,
      expect: () => [choose(notice: CheckoutNotice.previousExpired)],
    );

    for (final (ref, from) in [
      ('abc', '0100'),
      ('x' * 65, '0100'),
      ('REF1234', 'ab'),
      ('REF1234', 'y' * 65),
      ('   abc  ', '0100'),
    ]) {
      blocTest<CheckoutCubit, CheckoutState>(
        'invalid input (${ref.length}, ${from.length}) skips the repo',
        build: build,
        act: (c) async {
          await ready(c);
          await c.submitProof(ref, from);
        },
        skip: 3,
        expect: () => [
          isA<CheckoutAwaitingPayment>().having(
            (s) => s.actionError?.code,
            'error',
            ErrorCodes.invalidInput,
          ),
        ],
        verify: (_) => verifyNoSubmit(),
      );
    }

    blocTest<CheckoutCubit, CheckoutState>(
      'no image picked -> proof_missing, repo not called',
      build: () {
        stubStatus(PurchaseAwaitingPayment(order('awaiting_payment')));
        return build();
      },
      act: (c) async {
        await c.load('sat-math');
        await c.submitProof('REF1234', '0100');
      },
      skip: 2,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.actionError?.code,
          'error',
          ErrorCodes.proofMissing,
        ),
      ],
      verify: (_) => verifyNoSubmit(),
    );
  });

  group('refresh', () {
    blocTest<CheckoutCubit, CheckoutState>(
      'moves from under review to enrolled without a loading screen',
      build: () {
        stubStatus(PurchaseUnderReview(order('under_review')));
        return build();
      },
      act: (c) async {
        await c.load('sat-math');
        stubStatus(const PurchaseEnrolled());
        await c.refresh();
      },
      skip: 2,
      expect: () => [const CheckoutEnrolled(course)],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'failure keeps the current state with actionError',
      build: () {
        stubStatus(PurchaseUnderReview(order('under_review')));
        return build();
      },
      act: (c) async {
        await c.load('sat-math');
        when(
          () => status('course-1'),
        ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
        await c.refresh();
      },
      skip: 2,
      expect: () => [
        isA<CheckoutUnderReview>().having(
          (s) => s.actionError?.code,
          'error',
          ErrorCodes.network,
        ),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'does nothing before a course is loaded',
      build: build,
      act: (c) => c.refresh(),
      expect: () => <CheckoutState>[],
    );
  });

  group('races and teardown', () {
    Completer<Result<Order>>? pendingCreate;
    Completer<Result<void>>? pendingSubmit;

    Future<void> toAwaiting(CheckoutCubit c) async {
      stubStatus(PurchaseAwaitingPayment(order('awaiting_payment')));
      await c.load('sat-math');
    }

    blocTest<CheckoutCubit, CheckoutState>(
      'pickProof result is dropped when the state changed meanwhile',
      build: build,
      act: (c) async {
        await toAwaiting(c);
        final pending = Completer<Result<PickedImage>>();
        when(() => picker.pickImage()).thenAnswer((_) => pending.future);
        final f = c.pickProof();
        stubStatus(PurchaseUnderReview(order('under_review')));
        await c.refresh();
        pending.complete(Success(image()));
        await f;
      },
      skip: 2,
      expect: () => [isA<CheckoutUnderReview>()],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'submitProof ok but status re-read fails -> actionError, not stuck',
      build: () {
        when(
          () => payments.submitProof(
            orderId: any(named: 'orderId'),
            reference: any(named: 'reference'),
            sender: any(named: 'sender'),
            proof: any(named: 'proof'),
          ),
        ).thenAnswer((_) async => const Success(null));
        when(
          () => picker.pickImage(),
        ).thenAnswer((_) async => Success(image()));
        return build();
      },
      act: (c) async {
        await toAwaiting(c);
        await c.pickProof();
        when(
          () => status('course-1'),
        ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
        await c.submitProof('REF1234', '0100');
      },
      skip: 3,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.isSubmitting,
          'submitting',
          true,
        ),
        isA<CheckoutAwaitingPayment>()
            .having((s) => s.isSubmitting, 'submitting', false)
            .having((s) => s.actionError?.code, 'error', ErrorCodes.network),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'cancelOrder ok but status re-read fails -> actionError, not failed',
      build: () {
        when(
          () => payments.cancelOrder('order-1'),
        ).thenAnswer((_) async => const Success(null));
        return build();
      },
      act: (c) async {
        await toAwaiting(c);
        when(
          () => status('course-1'),
        ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
        await c.cancelOrder();
      },
      skip: 2,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.isSubmitting,
          'submitting',
          true,
        ),
        isA<CheckoutAwaitingPayment>()
            .having((s) => s.isSubmitting, 'submitting', false)
            .having((s) => s.actionError?.code, 'error', ErrorCodes.network),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'a newer load wins over a slower earlier one',
      build: build,
      act: (c) async {
        final slow = Completer<Result<PurchaseStatus>>();
        when(() => status('course-1')).thenAnswer((_) => slow.future);
        final first = c.load('sat-math');
        await Future<void>.delayed(Duration.zero);
        stubStatus(const PurchaseEnrolled());
        await c.load('sat-math');
        slow.complete(const Success(PurchaseNone()));
        await first;
      },
      // The second identical loading state is de-duplicated by Bloc.
      expect: () => [const CheckoutLoading(), const CheckoutEnrolled(course)],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'refresh is ignored while a submit is running',
      build: () {
        final pending = Completer<Result<void>>();
        when(
          () => payments.cancelOrder('order-1'),
        ).thenAnswer((_) => pending.future);
        addTearDown(() => pending.complete(const Success(null)));
        return build();
      },
      act: (c) async {
        await toAwaiting(c);
        unawaited(c.cancelOrder());
        await Future<void>.delayed(Duration.zero);
        await c.refresh();
      },
      skip: 2,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.isSubmitting,
          'submitting',
          true,
        ),
      ],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'closing during createOrder does not emit or throw',
      build: () {
        stubStatus(const PurchaseNone());
        final pending = Completer<Result<Order>>();
        when(
          () => payments.createOrder(
            courseId: any(named: 'courseId'),
            method: any(named: 'method'),
            testDate: any(named: 'testDate'),
            couponCode: any(named: 'couponCode'),
          ),
        ).thenAnswer((_) => pending.future);
        pendingCreate = pending;
        return build();
      },
      act: (c) async {
        await c.load('sat-math');
        final f = c.createOrder(PaymentMethod.wallet, testDate);
        await Future<void>.delayed(Duration.zero);
        await c.close();
        pendingCreate!.complete(Success(createdOrder()));
        await f;
      },
      skip: 2,
      expect: () => [choose(submitting: true)],
    );

    blocTest<CheckoutCubit, CheckoutState>(
      'closing during submitProof does not emit or throw',
      build: () {
        final pending = Completer<Result<void>>();
        when(
          () => payments.submitProof(
            orderId: any(named: 'orderId'),
            reference: any(named: 'reference'),
            sender: any(named: 'sender'),
            proof: any(named: 'proof'),
          ),
        ).thenAnswer((_) => pending.future);
        when(
          () => picker.pickImage(),
        ).thenAnswer((_) async => Success(image()));
        pendingSubmit = pending;
        return build();
      },
      act: (c) async {
        await toAwaiting(c);
        await c.pickProof();
        final f = c.submitProof('REF1234', '0100');
        await Future<void>.delayed(Duration.zero);
        await c.close();
        pendingSubmit!.complete(const Success(null));
        await f;
      },
      skip: 3,
      expect: () => [
        isA<CheckoutAwaitingPayment>().having(
          (s) => s.isSubmitting,
          'submitting',
          true,
        ),
      ],
    );
  });
}
