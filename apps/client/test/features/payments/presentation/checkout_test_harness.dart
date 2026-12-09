import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/course_page.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/payments/data/models/order_model.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';
import 'package:sat_east_client/features/payments/presentation/screens/checkout_screen.dart';

import '../payments_fixtures.dart';

class MockCheckoutCubit extends MockCubit<CheckoutState>
    implements CheckoutCubit {}

const checkoutCourse = CoursePage(
  id: 'course-1',
  slug: 'sat-math',
  title: 'SAT Math',
  description: null,
  price: Price(currency: 'EGP', amountMinor: 150000),
  units: [],
);

/// A fixed "today" for the date picker.
final checkoutNow = DateTime(2026, 12, 9, 15);

/// An order whose deadline has no UTC offset, so it renders the same in any
/// time zone.
Order checkoutOrder(String status, {String? rejectReason}) => orderFromJson({
  ...orderJson(status: status),
  'expires_at': '2026-12-12T10:00:00',
  'reject_reason': rejectReason,
});

/// A cubit stub that reports [state] and accepts every command.
MockCheckoutCubit checkoutCubit(CheckoutState state) {
  final cubit = MockCheckoutCubit();
  whenListen(cubit, const Stream<CheckoutState>.empty(), initialState: state);
  when(() => cubit.load(any())).thenAnswer((_) async {});
  when(cubit.refresh).thenAnswer((_) async {});
  when(cubit.cancelOrder).thenAnswer((_) async {});
  when(cubit.pickProof).thenAnswer((_) async {});
  when(
    () => cubit.createOrder(any(), any(), coupon: any(named: 'coupon')),
  ).thenAnswer((_) async {});
  when(() => cubit.submitProof(any(), any())).thenAnswer((_) async {});
  return cubit;
}

void registerCheckoutFallbacks() {
  registerFallbackValue(PaymentMethod.instapay);
  registerFallbackValue(DateTime(2026));
}

/// The checkout view inside a router (the frame reads `canPop`).
Widget checkoutView(CheckoutCubit cubit, {VoidCallback? onOpenCourse}) =>
    BlocProvider<CheckoutCubit>.value(
      value: cubit,
      child: CheckoutView(
        slug: 'sat-math',
        now: () => checkoutNow,
        onOpenCourse: onOpenCourse ?? () {},
      ),
    );

Future<void> pumpCheckout(
  WidgetTester tester,
  CheckoutCubit cubit, {
  double width = 360,
  VoidCallback? onOpenCourse,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/buy',
    routes: [
      GoRoute(
        path: '/buy',
        builder: (_, _) => checkoutView(cubit, onOpenCourse: onOpenCourse),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
  await tester.pumpAndSettle();
}
