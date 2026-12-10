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
import 'package:sat_east_client/features/activation/presentation/cubit/activation_cubit.dart';
import 'package:sat_east_client/features/activation/presentation/screens/activate_screen.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_in_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/web_only_screen.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_state.dart';
import 'package:sat_east_client/features/payments/presentation/screens/checkout_screen.dart';
import 'package:sat_east_client/features/payments/presentation/screens/orders_screen.dart';

import '../../features/activation/activation_fixtures.dart';
import '../../features/auth/presentation/screens/auth_screen_harness.dart';
import 'fake_home_cubit.dart';

class _MockCheckoutCubit extends MockCubit<CheckoutState>
    implements CheckoutCubit {}

class _MockOrdersCubit extends MockCubit<OrdersState> implements OrdersCubit {}

const _student = AuthSignedIn(AppUser(id: 'u1', email: 'a@b.co'));
const _teacher = AuthSignedIn(
  AppUser(id: 't1', email: 't@b.co', role: UserRole.teacher),
);
const _assistant = AuthSignedIn(
  AppUser(id: 'a1', email: 'as@b.co', role: UserRole.assistant),
);
const _signedOut = AuthSignedOut();
const _buy = '/catalogue/sat-math/buy';

Future<GoRouter> _pump(
  WidgetTester tester, {
  required String location,
  required AuthState state,
  required bool accessApp,
}) async {
  final auth = mockCubit(state);
  final refresh = ValueNotifier(0);
  addTearDown(refresh.dispose);
  final router = createRouter(
    initialLocation: location,
    includeGallery: false,
    includePurchase: true,
    accessApp: accessApp,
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
  return router;
}

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

void main() {
  setUpAll(preloadDeferredRoutes);

  setUp(() async {
    getIt
      ..registerSingleton<Captcha>(const NoCaptcha())
      ..registerFactory<ActivationCubit>(
        () => ActivationCubit(FakeActivationRepository()),
      )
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
    await registerFakeHomeCubit();
  });
  tearDown(() async {
    await getIt.reset();
  });

  group('A2: access app', () {
    for (final (name, state) in [
      ('teacher', _teacher),
      ('assistant', _assistant),
    ]) {
      for (final location in [
        AppRoutes.home,
        AppRoutes.teacher,
        '${AppRoutes.teacher}/courses/c1',
        AppRoutes.courses,
        AppRoutes.signIn,
      ]) {
        testWidgets('staff ($name) at $location lands on /web-only', (
          tester,
        ) async {
          final router = await _pump(
            tester,
            location: location,
            state: state,
            accessApp: true,
          );
          expect(_path(router), AppRoutes.webOnly);
          expect(find.byType(WebOnlyScreen), findsOneWidget);
        });
      }
    }

    test(
      'authRedirect sends an assistant to /web-only before sales confinement',
      () {
        for (final path in [
          AppRoutes.home,
          AppRoutes.teacherSalesRequests,
          AppRoutes.teacherSales,
        ]) {
          expect(
            authRedirect(
              _assistant,
              path,
              galleryEnabled: false,
              purchaseEnabled: true,
              accessApp: true,
            ),
            AppRoutes.webOnly,
          );
        }
        expect(
          authRedirect(
            _assistant,
            AppRoutes.home,
            galleryEnabled: false,
            purchaseEnabled: true,
          ),
          AppRoutes.teacherSalesRequests,
        );
      },
    );

    for (final path in [
      AppRoutes.teacherSales,
      AppRoutes.teacherSalesRequests,
      AppRoutes.teacherSalesPrices,
      AppRoutes.teacherSalesAssistants,
    ]) {
      testWidgets('student at $path has no sales route', (tester) async {
        final router = await _pump(
          tester,
          location: path,
          state: _student,
          accessApp: true,
        );
        expect(_path(router), isNot(startsWith(AppRoutes.teacherSales)));
        expect(find.byType(WebOnlyScreen), findsNothing);
      });
    }

    for (final location in [AppRoutes.activate, _buy, AppRoutes.orders]) {
      testWidgets('student at $location has no such route', (tester) async {
        await _pump(
          tester,
          location: location,
          state: _student,
          accessApp: true,
        );
        expect(find.byType(ActivateScreen), findsNothing);
        expect(find.byType(CheckoutScreen), findsNothing);
        expect(find.byType(OrdersScreen), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('student is sent away from /web-only', (tester) async {
      final router = await _pump(
        tester,
        location: AppRoutes.webOnly,
        state: _student,
        accessApp: true,
      );
      expect(_path(router), AppRoutes.home);
      expect(find.byType(WebOnlyScreen), findsNothing);
    });

    testWidgets('student at the teacher area still goes home', (tester) async {
      final router = await _pump(
        tester,
        location: AppRoutes.teacher,
        state: _student,
        accessApp: true,
      );
      expect(_path(router), AppRoutes.home);
    });

    testWidgets('signed out at /web-only goes to sign-in', (tester) async {
      final router = await _pump(
        tester,
        location: AppRoutes.webOnly,
        state: _signedOut,
        accessApp: true,
      );
      expect(_path(router), AppRoutes.signIn);
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('signed out at home goes to sign-in', (tester) async {
      final router = await _pump(
        tester,
        location: AppRoutes.home,
        state: _signedOut,
        accessApp: true,
      );
      expect(_path(router), AppRoutes.signIn);
    });
  });

  group('A2: web (accessApp false) is unchanged', () {
    test('assistant goes to sales, not to /web-only', () {
      for (final path in [AppRoutes.signIn, AppRoutes.home]) {
        expect(
          authRedirect(
            _assistant,
            path,
            galleryEnabled: false,
            purchaseEnabled: true,
          ),
          AppRoutes.teacherSalesRequests,
        );
      }
    });

    testWidgets('student at /web-only has no such route', (tester) async {
      await _pump(
        tester,
        location: AppRoutes.webOnly,
        state: _student,
        accessApp: false,
      );
      expect(find.byType(WebOnlyScreen), findsNothing);
    });

    testWidgets('student reaches activate, checkout and orders', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        location: AppRoutes.activate,
        state: _student,
        accessApp: false,
      );
      expect(_path(router), AppRoutes.activate);
      expect(find.byType(ActivateScreen), findsOneWidget);
      await _pump(tester, location: _buy, state: _student, accessApp: false);
      expect(find.byType(CheckoutScreen), findsOneWidget);
      await _pump(
        tester,
        location: AppRoutes.orders,
        state: _student,
        accessApp: false,
      );
      expect(find.byType(OrdersScreen), findsOneWidget);
    });
  });
}
