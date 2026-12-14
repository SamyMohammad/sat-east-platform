import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/screens/sales_screen.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/assistants_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/code_batch_view.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/codes_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/coupons_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/prices_tab.dart';
import 'package:sat_east_client/features/teacher/shell/teacher_bottom_navigation.dart';

import '../../features/auth/presentation/screens/auth_screen_harness.dart'
    as auth_screens;
import '../../features/teacher/review/review_fixtures.dart';
import '../../features/teacher/sales/codes_fixtures.dart';
import '../../features/teacher/sales/coupons_fixtures.dart';
import '../../features/teacher/sales/sales_fixtures.dart';

late FakeReviewRepository _review;
late FakeSalesRepository _sales;
late FakeCouponsRepository _coupons;
late FakeActivationCodesRepository _codes;

Future<GoRouter> _pump(
  WidgetTester tester, {
  required String location,
  required bool purchase,
  UserRole? role,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 900);
  addTearDown(tester.view.reset);
  final auth = role == null
      ? null
      : auth_screens.mockCubit(
          AuthSignedIn(AppUser(id: 'u1', email: 'e', role: role)),
        );
  final refresh = ValueNotifier(0);
  addTearDown(refresh.dispose);
  final router = createRouter(
    initialLocation: location,
    includePurchase: purchase,
    auth: auth,
    refresh: auth == null ? null : refresh,
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    router.dispose();
  });
  Widget app = MaterialApp.router(
    theme: AppTheme.light(),
    routerConfig: router,
  );
  if (auth != null) {
    app = BlocProvider<AuthCubit>.value(value: auth, child: app);
  }
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
  return router;
}

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

void main() {
  setUp(() {
    _review = FakeReviewRepository();
    registerReviewFakes(repository: _review);
    _sales = FakeSalesRepository();
    registerSalesFakes(repository: _sales);
    _coupons = FakeCouponsRepository();
    registerCouponsFakes(repository: _coupons);
    _codes = FakeActivationCodesRepository();
    registerCodesFakes(repository: _codes);
  });
  tearDown(() async {
    await unregisterReviewFakes();
    await unregisterSalesFakes();
    await unregisterCouponsFakes();
    await unregisterCodesFakes();
    await getIt.reset();
  });

  testWidgets('PAY-03: /teacher/sales lands on the requests tab', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      location: AppRoutes.teacherSales,
      purchase: true,
      role: UserRole.teacher,
    );
    expect(_path(router), AppRoutes.teacherSalesRequests);
    expect(find.byType(SalesScreen), findsOneWidget);
    expect(find.byType(TabBar), findsOneWidget);
    expect(
      tester.widget<TabBar>(find.byType(TabBar)).controller!.index,
      0,
    );
  });

  for (final entry in {
    AppRoutes.teacherSalesCoupons: 1,
    AppRoutes.teacherSalesCodes: 2,
    AppRoutes.teacherSalesCodeBatch('b1'): 2,
    AppRoutes.teacherSalesPrices: 3,
    AppRoutes.teacherSalesAssistants: 4,
  }.entries) {
    testWidgets('ADM-05: a teacher reaches ${entry.key}', (tester) async {
      final router = await _pump(
        tester,
        location: entry.key,
        purchase: true,
        role: UserRole.teacher,
      );
      expect(_path(router), entry.key);
      expect(
        tester.widget<TabBar>(find.byType(TabBar)).controller!.index,
        entry.value,
      );
    });
  }

  testWidgets('ADM-08: an assistant sees Requests without tabs or review', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      location: AppRoutes.home,
      purchase: true,
      role: UserRole.assistant,
    );
    expect(_path(router), AppRoutes.teacherSalesRequests);
    expect(find.byType(SalesScreen), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(TeacherBottomNavigation), findsNothing);
    expect(_review.countCalls, 0);
  });

  for (final location in [
    AppRoutes.teacherSalesCoupons,
    AppRoutes.teacherSalesCodes,
    AppRoutes.teacherSalesCodeBatch('b1'),
    AppRoutes.teacherSalesPrices,
    AppRoutes.teacherSalesAssistants,
  ]) {
    testWidgets('ADM-05: an assistant never reaches $location', (tester) async {
      final router = await _pump(
        tester,
        location: location,
        purchase: true,
        role: UserRole.assistant,
      );
      expect(_path(router), AppRoutes.teacherSalesRequests);
      expect(find.byType(PricesTab), findsNothing);
      expect(find.byType(AssistantsTab), findsNothing);
      expect(find.byType(CouponsTab), findsNothing);
      expect(_sales.pricesCalls, 0, reason: 'no teacher-only RPC is called');
      expect(_sales.assistantsCalls, 0);
      expect(_coupons.listCalls, 0);
      expect(_codes.listCalls, isEmpty);
      expect(_codes.batchCalls, isEmpty);
      expect(find.byType(CodesTab), findsNothing);
      expect(find.byType(CodeBatchView), findsNothing);
    });
  }

  for (final entry in {
    AppRoutes.teacherSalesCoupons: CouponsTab,
    AppRoutes.teacherSalesCodes: CodesTab,
    AppRoutes.teacherSalesCodeBatch('b1'): CodeBatchView,
    AppRoutes.teacherSalesPrices: PricesTab,
    AppRoutes.teacherSalesAssistants: AssistantsTab,
  }.entries) {
    testWidgets('ADM-05: a teacher sees the tab body at ${entry.key}', (
      tester,
    ) async {
      await _pump(
        tester,
        location: entry.key,
        purchase: true,
        role: UserRole.teacher,
      );
      expect(
        find.byWidgetPredicate((w) => w.runtimeType == entry.value),
        findsOneWidget,
      );
    });
  }

  for (final location in [
    AppRoutes.teacherSales,
    AppRoutes.teacherSalesRequests,
    AppRoutes.teacherSalesCoupons,
    AppRoutes.teacherSalesCodes,
    AppRoutes.teacherSalesCodeBatch('b1'),
    AppRoutes.teacherSalesPrices,
    AppRoutes.teacherSalesAssistants,
  ]) {
    testWidgets('PAY-03: $location is not a route when purchase is off', (
      tester,
    ) async {
      await _pump(tester, location: location, purchase: false);
      expect(find.byType(SalesScreen), findsNothing);
    });
  }
}
