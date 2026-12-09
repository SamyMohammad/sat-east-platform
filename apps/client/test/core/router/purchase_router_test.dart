import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_in_screen.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_state.dart';
import 'package:sat_east_client/features/payments/presentation/screens/checkout_screen.dart';
import 'package:sat_east_client/features/payments/presentation/screens/orders_screen.dart';

import '../../features/auth/presentation/screens/auth_screen_harness.dart';

class _MockCheckoutCubit extends MockCubit<CheckoutState>
    implements CheckoutCubit {}

class _MockOrdersCubit extends MockCubit<OrdersState> implements OrdersCubit {}

const _signedIn = AuthSignedIn(AppUser(id: 'u1', email: 'a@b.co'));
const _buy = '/catalogue/sat-math/buy';

Future<_Handle> _pump(
  WidgetTester tester, {
  required String location,
  required AuthState state,
  required bool purchase,
}) async {
  final auth = mockCubit(state);
  final refresh = ValueNotifier(0);
  addTearDown(refresh.dispose);
  final router = createRouter(
    initialLocation: location,
    includePurchase: purchase,
    auth: auth,
    refresh: refresh,
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    BlocProvider<AuthCubit>.value(
      value: auth,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return _Handle(router);
}

class _Handle {
  _Handle(this.router);
  final GoRouter router;
  String get path => router.routeInformationProvider.value.uri.path;
}

void main() {
  setUp(() {
    getIt
      ..registerSingleton<Captcha>(const NoCaptcha())
      ..registerFactory<CheckoutCubit>(() {
        final cubit = _MockCheckoutCubit();
        whenListen(
          cubit,
          const Stream<CheckoutState>.empty(),
          initialState: const CheckoutLoading(),
        );
        when(() => cubit.load(any())).thenAnswer((_) async {});
        return cubit;
      })
      ..registerFactory<OrdersCubit>(() {
        final cubit = _MockOrdersCubit();
        whenListen(
          cubit,
          const Stream<OrdersState>.empty(),
          initialState: const OrdersLoading(),
        );
        when(cubit.load).thenAnswer((_) async {});
        return cubit;
      });
  });
  tearDown(() async {
    await getIt.reset();
  });

  for (final location in [_buy, AppRoutes.orders]) {
    testWidgets('PAY-02: signed out on $location goes to sign-in', (
      tester,
    ) async {
      final handle = await _pump(
        tester,
        location: location,
        state: const AuthSignedOut(),
        purchase: true,
      );
      expect(handle.path, AppRoutes.signIn);
      expect(find.byType(SignInScreen), findsOneWidget);
    });
  }

  testWidgets('PAY-02: signed in reaches the checkout route', (tester) async {
    final handle = await _pump(
      tester,
      location: _buy,
      state: _signedIn,
      purchase: true,
    );
    expect(handle.path, _buy);
    expect(find.byType(CheckoutScreen), findsOneWidget);
  });

  testWidgets('PAY-10: signed in reaches the orders route', (tester) async {
    final handle = await _pump(
      tester,
      location: AppRoutes.orders,
      state: _signedIn,
      purchase: true,
    );
    expect(handle.path, AppRoutes.orders);
    expect(find.byType(OrdersScreen), findsOneWidget);
  });

  for (final location in [_buy, AppRoutes.orders]) {
    testWidgets('PAY-02: $location is not a route when purchase is off', (
      tester,
    ) async {
      await _pump(
        tester,
        location: location,
        state: _signedIn,
        purchase: false,
      );
      expect(find.byType(CheckoutScreen), findsNothing);
      expect(find.byType(OrdersScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
