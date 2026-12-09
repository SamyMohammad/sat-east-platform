import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/payments/data/models/order_model.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_state.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/payments/presentation/screens/orders_screen.dart';

import '../payments_fixtures.dart';

class _MockOrdersCubit extends MockCubit<OrdersState> implements OrdersCubit {}

void main() {
  late _MockOrdersCubit cubit;
  String? opened;

  setUp(() {
    opened = null;
    cubit = _MockOrdersCubit();
    when(cubit.load).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    OrdersState state, {
    double width = 360,
  }) async {
    whenListen(
      cubit,
      const Stream<OrdersState>.empty(),
      initialState: state,
    );
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/orders',
      routes: [
        GoRoute(
          path: '/orders',
          builder: (_, _) => BlocProvider<OrdersCubit>.value(
            value: cubit,
            child: OrdersView(onOpenCourse: (slug) => opened = slug),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  final approved = orderFromJson({
    ...orderJson(id: 'a', status: 'approved'),
    'decided_at': '2026-12-10T09:00:00',
    'created_at': '2026-12-09T10:00:00',
  });
  final rejected = orderFromJson({
    ...orderJson(id: 'b', status: 'rejected'),
    'course_title': 'SAT Reading',
    'course_slug': 'sat-reading',
    'payment_method': 'wallet',
    'reject_reason': 'Amount did not match',
  });
  final noSlug = orderFromJson({
    ...orderJson(id: 'c', status: 'cancelled'),
    'course_title': 'Old course',
    'course_slug': null,
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('PAY-10: lists orders with plain-English details at $width', (
      tester,
    ) async {
      await pump(
        tester,
        OrdersLoaded([approved, rejected, noSlug]),
        width: width,
      );
      expect(find.text('SAT Math'), findsOneWidget);
      expect(find.textContaining('EGP 1,500'), findsWidgets);
      expect(find.textContaining('InstaPay'), findsNWidgets(2));
      expect(find.textContaining('Mobile wallet'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Rejected'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Reason: Amount did not match'), findsOneWidget);
      expect(find.textContaining('awaiting_payment'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PAY-10: shows the empty state at $width', (tester) async {
      await pump(tester, const OrdersEmpty(), width: width);
      expect(find.text(PaymentsCopy.ordersEmptyTitle), findsOneWidget);
    });

    testWidgets('PAY-10: shows the error and retries at $width', (
      tester,
    ) async {
      await pump(
        tester,
        const OrdersFailed(AppError(ErrorCodes.network)),
        width: width,
      );
      expect(find.text(PaymentsCopy.ordersLoadErrorTitle), findsOneWidget);
      expect(
        find.text(PaymentsCopy.errorBody(ErrorCodes.network)),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      verify(cubit.load).called(1);
    });
  }

  testWidgets('PAY-10: tapping a row opens its course purchase', (
    tester,
  ) async {
    await pump(tester, OrdersLoaded([approved, rejected, noSlug]));
    await tester.tap(find.text('SAT Reading'));
    expect(opened, 'sat-reading');
  });

  testWidgets('PAY-10: a row without a slug is not tappable', (tester) async {
    await pump(tester, OrdersLoaded([noSlug]));
    await tester.tap(find.text('Old course'));
    expect(opened, isNull);
  });
}
