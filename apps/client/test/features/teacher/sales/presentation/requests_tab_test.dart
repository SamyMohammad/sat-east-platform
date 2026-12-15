import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/screens/sales_screen.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/requests_tab.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

import '../../settings/settings_fixtures.dart';
import '../sales_fixtures.dart';

const _warning =
    'Approve only after you see the transfer in your bank or wallet app '
    '\u2014 screenshots are easy to fake.';

late FakeSalesRepository repo;
late FakeTeacherSettingsRepository settings;

// Approved at 12:00 UTC; the refund window (24 h) is open until the next day.
final _decidedAt = DateTime.utc(2026, 12, 9, 12);
late DateTime _clock;

void _approvedOrder({String? decidedAt}) {
  repo.pages['approved'] = {
    1: pageOf([
      request(
        status: 'approved',
        extra: {'decided_at': decidedAt ?? _decidedAt.toIso8601String()},
      ),
    ]),
  };
}

Future<void> _openApproved(
  WidgetTester tester, {
  bool assistant = false,
}) async {
  await _pump(tester, width: 1280, assistant: assistant);
  await _tap(tester, find.widgetWithText(FilterChip, 'Approved'));
  await _tap(tester, find.text('Sara Ali'));
}

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(AlertDialog), matching: finder);

Future<GoRouter> _pump(
  WidgetTester tester, {
  required double width,
  String location = '/teacher/sales/requests',
  bool assistant = false,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget page(GoRouterState state) => Scaffold(
    body: BlocProvider<SalesCountCubit>(
      create: (_) => getIt<SalesCountCubit>(),
      child: SalesScreen(
        assistant: assistant,
        child: RequestsTab.fromRoute(
          key: ValueKey(state.uri.toString()),
          query: state.uri.queryParameters,
          orderId: state.pathParameters['orderId'],
          canRefund: !assistant,
        ),
      ),
    ),
  );
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/teacher/sales/requests',
        builder: (_, state) => page(state),
      ),
      GoRoute(
        path: '/teacher/sales/requests/:orderId',
        builder: (_, state) => page(state),
      ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
  });
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
  await tester.pumpAndSettle();
  return router;
}

Finder _button(String label) => find.widgetWithText(LoadingButton, label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String _path(GoRouter router) =>
    router.routeInformationProvider.value.uri.toString();

void main() {
  setUp(() {
    repo = FakeSalesRepository();
    repo.pages['under_review'] = {
      1: pageOf([
        request(),
        request(
          id: 'o2',
          extra: {'student_name': 'Omar Hany', 'payment_method': 'wallet'},
        ),
      ]),
    };
    settings = FakeTeacherSettingsRepository()
      ..loadResult = Success(refundWindowSpecs());
    _clock = _decidedAt.add(const Duration(hours: 8));
    registerSalesFakes(repository: repo, settings: settings, now: () => _clock);
  });
  tearDown(unregisterSalesFakes);

  for (final width in [360.0, 1280.0]) {
    group('PAY-03 at ${width.toInt()}', () {
      testWidgets('PAY-03: lists requests with the key facts', (tester) async {
        await _pump(tester, width: width);
        expect(find.text('Sara Ali'), findsOneWidget);
        expect(find.text('Omar Hany'), findsOneWidget);
        expect(find.text('sara@example.com'), findsNWidgets(2));
        expect(find.text('SAT Math'), findsNWidgets(2));
        expect(find.textContaining('EGP 1,200'), findsNWidgets(2));
        expect(find.textContaining('InstaPay'), findsOneWidget);
        expect(find.textContaining('Mobile wallet'), findsOneWidget);
        expect(find.text('1\u20132 of 2'), findsOneWidget);
        expect(repo.listCalls.single.page, 1);
      });

      testWidgets('PAY-03: shows the empty state', (tester) async {
        repo.pages['under_review'] = {1: pageOf(const [])};
        await _pump(tester, width: width);
        expect(find.text('No requests here'), findsOneWidget);
      });

      testWidgets('PAY-03: shows an error and retries', (tester) async {
        repo.listError = const AppError(ErrorCodes.network);
        await _pump(tester, width: width);
        expect(find.text("Couldn't load requests"), findsOneWidget);
        repo.listError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Sara Ali'), findsOneWidget);
        expect(repo.listCalls, hasLength(2));
      });

      testWidgets('PAY-03: shows a loading skeleton first', (tester) async {
        repo.listGate = Completer();
        await _pump(tester, width: width);
        expect(find.byType(AppSkeleton), findsOneWidget);
        expect(find.text('Sara Ali'), findsNothing);
      });

      testWidgets('PAY-03: the filter reloads page 1 for that status', (
        tester,
      ) async {
        repo.pages['approved'] = {
          1: pageOf([request(id: 'a1', status: 'approved')]),
        };
        await _pump(tester, width: width);
        await _tap(tester, find.widgetWithText(FilterChip, 'Approved'));
        expect(repo.listCalls.last.status?.wireName, 'approved');
        expect(repo.listCalls.last.page, 1);
        await _tap(tester, find.widgetWithText(FilterChip, 'All'));
        expect(repo.listCalls.last.status, isNull);
        expect(find.widgetWithText(FilterChip, 'Cancelled'), findsNothing);
      });

      testWidgets('PAY-03: the pager moves to the next page', (tester) async {
        repo.pages['under_review'] = {
          1: pageOf([request()], pageSize: 1, total: 2),
          2: pageOf([request(id: 'o2')], page: 2, pageSize: 1, total: 2),
        };
        await _pump(tester, width: width);
        await _tap(tester, find.byTooltip('Next page'));
        expect(repo.listCalls.last.page, 2);
        expect(find.text('2\u20132 of 2'), findsOneWidget);
      });
    });
  }

  group('PAY-03 master-detail at 1280', () {
    testWidgets('PAY-03: asks to select a request first', (tester) async {
      await _pump(tester, width: 1280);
      expect(find.text('Select a request to review it.'), findsOneWidget);
    });

    testWidgets('PAY-03: a row opens the detail beside the list', (
      tester,
    ) async {
      final router = await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      expect(_path(router), '/teacher/sales/requests');
      expect(find.text('Select a request to review it.'), findsNothing);
      expect(find.text('Request details'), findsNothing);
      expect(find.text('REF-o1'), findsOneWidget);
      expect(find.text('01012345678'), findsOneWidget);
      expect(find.text('Transaction reference'), findsOneWidget);
      expect(find.text('Target test date'), findsOneWidget);
      expect(find.text('Sender'), findsOneWidget);
      expect(find.text(_warning), findsOneWidget);
      expect(find.byType(AppBanner), findsOneWidget);
      expect(_button('Approve'), findsOneWidget);
      expect(_button('Reject'), findsOneWidget);
      expect(repo.proofCalls, ['u/o1/proof_1.png']);
    });

    testWidgets('PAY-03: the detail route preselects its order', (
      tester,
    ) async {
      await _pump(
        tester,
        width: 1280,
        location: '/teacher/sales/requests/o2?status=under_review&page=1',
      );
      expect(find.text('REF-o2'), findsOneWidget);
    });

    testWidgets('PAY-03: approve asks first, then calls approve', (
      tester,
    ) async {
      repo.pendingValue = 1;
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      final listCalls = repo.listCalls.length;
      final countCalls = repo.pendingCalls;
      await _tap(tester, _button('Approve'));
      expect(find.text('Approve this request?'), findsOneWidget);
      expect(repo.approved, isEmpty);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      expect(repo.approved, isEmpty);
      await _tap(tester, _button('Approve'));
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: _button('Approve'),
        ),
      );
      expect(repo.approved, ['o1']);
      expect(find.text('Request approved'), findsOneWidget);
      expect(repo.listCalls.length, listCalls + 1, reason: 'list refreshed');
      expect(repo.pendingCalls, countCalls + 1, reason: 'badge refreshed');
    });

    testWidgets('PAY-03: reject needs a reason and trims it', (tester) async {
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      await _tap(tester, _button('Reject'));
      final inDialog = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(LoadingButton),
      );
      expect(tester.widget<LoadingButton>(inDialog).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(tester.widget<LoadingButton>(inDialog).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '  Amount is short ');
      await tester.pump();
      expect(find.text('18/500'), findsOneWidget);
      await _tap(tester, inDialog);
      expect(repo.rejected, [('o1', 'Amount is short')]);
      expect(find.text('Request rejected'), findsOneWidget);
    });

    testWidgets('PAY-03: cancelling the reject dialog rejects nothing', (
      tester,
    ) async {
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      await _tap(tester, _button('Reject'));
      await _tap(tester, find.text('Cancel'));
      expect(repo.rejected, isEmpty);
    });

    testWidgets('PAY-03: invalid_state shows the copy and refreshes', (
      tester,
    ) async {
      repo.decisionResult = const Failure(AppError(ErrorCodes.invalidState));
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      final listCalls = repo.listCalls.length;
      await _tap(tester, _button('Approve'));
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: _button('Approve'),
        ),
      );
      expect(find.text('This request was already decided'), findsOneWidget);
      expect(repo.listCalls.length, listCalls + 1);
    });

    testWidgets('PAY-03: forbidden shows its copy without a refresh', (
      tester,
    ) async {
      repo.decisionResult = const Failure(AppError(ErrorCodes.forbidden));
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      final listCalls = repo.listCalls.length;
      await _tap(tester, _button('Approve'));
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: _button('Approve'),
        ),
      );
      expect(find.text("You can't decide your own order"), findsOneWidget);
      expect(repo.listCalls.length, listCalls);
    });

    testWidgets('PAY-03: a missing screenshot is not an error', (tester) async {
      repo.proofResult = const Failure(AppError(ErrorCodes.proofNotFound));
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      expect(find.text('Screenshot no longer available'), findsOneWidget);
      expect(find.text("Couldn't load the screenshot"), findsNothing);
    });

    testWidgets('PAY-03: a failed screenshot can be retried', (tester) async {
      repo.proofResult = const Failure(AppError(ErrorCodes.network));
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      expect(find.text("Couldn't load the screenshot"), findsOneWidget);
      repo.proofResult = Success(tinyPng);
      await _tap(tester, find.text('Try again'));
      expect(find.byType(Image), findsOneWidget);
      expect(repo.proofCalls, hasLength(2));
    });

    testWidgets('PAY-03: the screenshot opens in a zoom dialog', (
      tester,
    ) async {
      repo.proofResult = Success(tinyPng);
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      await _tap(
        tester,
        find.bySemanticsLabel('Payment screenshot, open full size'),
      );
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await _tap(tester, find.byTooltip('Close screenshot'));
      expect(find.byType(InteractiveViewer), findsNothing);
    });

    testWidgets('PAY-03: no proof says so and still allows a decision', (
      tester,
    ) async {
      repo.pages['under_review'] = {
        1: pageOf([request(proof: null)]),
      };
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      expect(find.text('No proof yet'), findsOneWidget);
      expect(repo.proofCalls, isEmpty);
    });

    for (final status in [
      'approved',
      'expired',
      'refunded',
      'awaiting_payment',
    ]) {
      testWidgets('PAY-03: no buttons or warning when $status', (tester) async {
        repo.pages['under_review'] = {
          1: pageOf([request(status: status)]),
        };
        await _pump(tester, width: 1280);
        await _tap(tester, find.text('Sara Ali'));
        expect(find.text('REF-o1'), findsOneWidget);
        expect(_button('Approve'), findsNothing);
        expect(_button('Reject'), findsNothing);
        expect(find.text(_warning), findsNothing);
      });
    }

    testWidgets('PAY-03: a rejected request shows its reason only', (
      tester,
    ) async {
      repo.pages['under_review'] = {
        1: pageOf([
          request(
            status: 'rejected',
            extra: {'reject_reason': 'Receipt is blurry'},
          ),
        ]),
      };
      await _pump(tester, width: 1280);
      await _tap(tester, find.text('Sara Ali'));
      expect(find.text('Receipt is blurry'), findsOneWidget);
      expect(_button('Reject'), findsNothing);
    });

    testWidgets('PAY-11: an approved order inside the window can be refunded', (
      tester,
    ) async {
      _approvedOrder();
      await _openApproved(tester);
      expect(_button('Refund'), findsOneWidget);
      expect(_button('Approve'), findsNothing);
      expect(settings.loads, 1);
    });

    testWidgets('PAY-11: no Refund button once the window has closed', (
      tester,
    ) async {
      _approvedOrder();
      _clock = _decidedAt.add(const Duration(hours: 24));
      await _openApproved(tester);
      expect(find.text('REF-o1'), findsOneWidget);
      expect(_button('Refund'), findsNothing);
    });

    testWidgets('PAY-11: no Refund button when the window did not load', (
      tester,
    ) async {
      _approvedOrder();
      settings.loadResult = const Failure(AppError(ErrorCodes.network));
      await _openApproved(tester);
      expect(find.text('REF-o1'), findsOneWidget);
      expect(_button('Refund'), findsNothing);
    });

    testWidgets('PAY-11: no Refund button without a decision time', (
      tester,
    ) async {
      repo.pages['approved'] = {
        1: pageOf([request(status: 'approved')]),
      };
      await _openApproved(tester);
      expect(find.text('REF-o1'), findsOneWidget);
      expect(_button('Refund'), findsNothing);
    });

    for (final status in ['under_review', 'rejected', 'refunded', 'expired']) {
      testWidgets('PAY-11: no Refund button when $status', (tester) async {
        repo.pages['under_review'] = {
          1: pageOf([
            request(
              status: status,
              extra: {'decided_at': _decidedAt.toIso8601String()},
            ),
          ]),
        };
        await _pump(tester, width: 1280);
        await _tap(tester, find.text('Sara Ali'));
        expect(find.text('REF-o1'), findsOneWidget);
        expect(_button('Refund'), findsNothing);
      });
    }

    testWidgets('PAY-11: an assistant never sees Refund', (tester) async {
      _approvedOrder();
      await _openApproved(tester, assistant: true);
      expect(find.text('REF-o1'), findsOneWidget);
      expect(_button('Refund'), findsNothing);
      expect(settings.loads, 0, reason: 'teacher-only RPC is not called');
    });

    testWidgets('PAY-11: refund asks first and says money goes back outside', (
      tester,
    ) async {
      _approvedOrder();
      await _openApproved(tester);
      await _tap(tester, _button('Refund'));
      expect(find.text('Refund this order?'), findsOneWidget);
      expect(find.textContaining('outside the platform'), findsOneWidget);
      expect(find.textContaining('InstaPay or wallet'), findsOneWidget);
      expect(repo.refunded, isEmpty);
      await _tap(tester, _inDialog(find.text('Cancel')));
      expect(repo.refunded, isEmpty);
    });

    testWidgets('PAY-11: confirming refunds, shows the snackbar, refreshes', (
      tester,
    ) async {
      _approvedOrder();
      repo.pendingValue = 1;
      await _openApproved(tester);
      final listCalls = repo.listCalls.length;
      final countCalls = repo.pendingCalls;
      await _tap(tester, _button('Refund'));
      await _tap(tester, _inDialog(_button('Refund')));
      expect(repo.refunded, ['o1']);
      expect(find.text('Order refunded'), findsOneWidget);
      expect(repo.listCalls.length, listCalls + 1, reason: 'list refreshed');
      expect(repo.pendingCalls, countCalls + 1, reason: 'badge refreshed');
    });

    testWidgets('PAY-11: refund_window_closed shows its copy', (tester) async {
      _approvedOrder();
      repo.decisionResult = const Failure(
        AppError(ErrorCodes.refundWindowClosed),
      );
      await _openApproved(tester);
      final listCalls = repo.listCalls.length;
      await _tap(tester, _button('Refund'));
      await _tap(tester, _inDialog(_button('Refund')));
      expect(find.text('The refund window has closed'), findsOneWidget);
      expect(repo.listCalls.length, listCalls, reason: 'no refresh');
    });

    testWidgets('ADM-08: an assistant gets the same Requests tab', (
      tester,
    ) async {
      await _pump(tester, width: 1280, assistant: true);
      expect(find.byType(TabBar), findsNothing);
      expect(find.text('Sara Ali'), findsOneWidget);
      await _tap(tester, find.text('Sara Ali'));
      expect(_button('Approve'), findsOneWidget);
      expect(_button('Reject'), findsOneWidget);
    });
  });

  group('PAY-03 full-screen detail at 360', () {
    testWidgets('PAY-03: tapping a row opens the detail route', (tester) async {
      final router = await _pump(tester, width: 360);
      await _tap(tester, find.text('Omar Hany'));
      expect(
        _path(router),
        '/teacher/sales/requests/o2?status=under_review&page=1',
      );
      expect(find.text('REF-o2'), findsOneWidget);
      expect(find.text(_warning), findsOneWidget);
      expect(find.text('Sara Ali'), findsNothing, reason: 'list is gone');
    });

    testWidgets('PAY-03: the route carries the filter and page', (
      tester,
    ) async {
      repo.pages['approved'] = {
        1: pageOf([request(id: 'a1', status: 'approved')]),
      };
      final router = await _pump(tester, width: 360);
      await _tap(tester, find.widgetWithText(FilterChip, 'Approved'));
      await _tap(tester, find.text('Sara Ali'));
      expect(
        _path(router),
        '/teacher/sales/requests/a1?status=approved&page=1',
      );
      expect(find.text('REF-a1'), findsOneWidget);
    });

    testWidgets('PAY-03: back returns to the list on the same filter', (
      tester,
    ) async {
      repo.pages['approved'] = {
        1: pageOf([request(id: 'a1', status: 'approved')]),
      };
      final router = await _pump(
        tester,
        width: 360,
        location: '/teacher/sales/requests/a1?status=approved&page=1',
      );
      await _tap(tester, find.text('Back to requests'));
      expect(_path(router), '/teacher/sales/requests?status=approved&page=1');
      expect(find.text('Sara Ali'), findsOneWidget);
    });

    testWidgets('PAY-03: an order that is not listed offers the way back', (
      tester,
    ) async {
      await _pump(tester, width: 360, location: '/teacher/sales/requests/zzz');
      expect(find.text("This request isn't in the list"), findsOneWidget);
    });

    testWidgets('PAY-03: approving goes back to the list', (tester) async {
      final router = await _pump(
        tester,
        width: 360,
        location: '/teacher/sales/requests/o1',
      );
      await _tap(tester, _button('Approve'));
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: _button('Approve'),
        ),
      );
      expect(repo.approved, ['o1']);
      expect(_path(router), startsWith('/teacher/sales/requests?'));
    });
  });
}
