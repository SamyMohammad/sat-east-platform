import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/code_batch_view.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

import '../codes_fixtures.dart';

late FakeActivationCodesRepository repo;
String? _clipboard;
bool _clipboardRefuses = false;

Future<GoRouter> _pump(WidgetTester tester, {required double width}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/teacher/sales/codes/b1',
    routes: [
      GoRoute(
        path: '/teacher/sales/codes',
        builder: (_, _) => const Scaffold(body: Text('Codes list')),
      ),
      GoRoute(
        path: '/teacher/sales/codes/:batchId',
        builder: (_, state) => Scaffold(
          body: CodeBatchView(batchId: state.pathParameters['batchId']!),
        ),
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

Finder _key(String key) => find.byKey(Key(key));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    repo = FakeActivationCodesRepository();
    registerCodesFakes(repository: repo);
    _clipboard = null;
    _clipboardRefuses = false;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          if (_clipboardRefuses) {
            throw PlatformException(code: 'denied');
          }
          _clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
  });
  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
    await unregisterCodesFakes();
  });

  for (final width in [360.0, 1280.0]) {
    group('PAY-06 batch at ${width.toInt()}', () {
      testWidgets('PAY-06: shows the batch and who redeemed what', (
        tester,
      ) async {
        await _pump(tester, width: width);
        expect(find.text('Spring class'), findsOneWidget);
        expect(
          find.text('SAT Math · 5 Dec 2026 · 7 of 25 redeemed'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Each code gives one student full access. Share it only with '
            'that student.',
          ),
          findsOneWidget,
        );
        expect(find.text('JKMN-PQRS-6789'), findsOneWidget);
        expect(
          find.text('Sara Ali · sara@example.com · 8 Dec 2026'),
          findsOneWidget,
        );
        expect(find.text('ABCD-EFGH-2345'), findsOneWidget);
        expect(find.text('Not used yet'), findsNWidgets(2));
        // Redeemed first, as the server orders them.
        expect(
          tester.getTopLeft(find.text('JKMN-PQRS-6789')).dy,
          lessThan(tester.getTopLeft(find.text('ABCD-EFGH-2345')).dy),
        );
      });

      testWidgets('PAY-06: a batch without a label says so', (tester) async {
        repo.batchDetail = detail(
          batchRow: batchJson(extra: {'note': null}),
        );
        await _pump(tester, width: width);
        expect(find.text('No label'), findsOneWidget);
      });

      testWidgets('PAY-06: a deleted student is still redeemed', (
        tester,
      ) async {
        repo.batchDetail = detail(
          codes: [redeemedCodeJson(name: null, email: null), codeJson()],
        );
        await _pump(tester, width: width);
        expect(find.text('Redeemed — account deleted'), findsOneWidget);
      });

      testWidgets('PAY-06: a student without a name shows the email', (
        tester,
      ) async {
        repo.batchDetail = detail(codes: [redeemedCodeJson(name: null)]);
        await _pump(tester, width: width);
        expect(
          find.text('sara@example.com · 8 Dec 2026'),
          findsOneWidget,
        );
      });

      testWidgets('PAY-06: copies the unused codes, one per line', (
        tester,
      ) async {
        await _pump(tester, width: width);
        await tester.ensureVisible(_key('batch-copy'));
        await tester.pumpAndSettle();
        await tester.tap(_key('batch-copy'));
        await tester.pumpAndSettle();
        expect(_clipboard, 'ABCD-EFGH-2345\nTUVW-XYZ2-3456');
        expect(find.text('Copied 2 codes'), findsOneWidget);
        expect(_clipboard, isNot(contains('JKMN')));
      });

      testWidgets('PAY-06: copying one code says "1 code"', (tester) async {
        repo.batchDetail = detail(codes: [redeemedCodeJson(), codeJson()]);
        await _pump(tester, width: width);
        await tester.tap(_key('batch-copy'));
        await tester.pumpAndSettle();
        expect(find.text('Copied 1 code'), findsOneWidget);
      });

      testWidgets('PAY-06: copy is disabled when nothing is left', (
        tester,
      ) async {
        repo.batchDetail = detail(codes: [redeemedCodeJson()]);
        await _pump(tester, width: width);
        final button = find.descendant(
          of: _key('batch-copy'),
          matching: find.byType(FilledButton),
        );
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        expect(_clipboard, isNull);
      });

      testWidgets('PAY-06: a refused clipboard is explained', (tester) async {
        _clipboardRefuses = true;
        await _pump(tester, width: width);
        await tester.ensureVisible(_key('batch-copy'));
        await tester.pumpAndSettle();
        await tester.tap(_key('batch-copy'));
        await tester.pumpAndSettle();
        expect(
          find.text("Couldn't copy. Select the codes and copy them yourself."),
          findsOneWidget,
        );
        expect(find.textContaining('Copied'), findsNothing);
      });

      testWidgets('PAY-06: an unknown batch is a not-found page', (
        tester,
      ) async {
        repo.batchError = const AppError(ErrorCodes.invalidInput);
        final router = await _pump(tester, width: width);
        expect(find.text("This batch doesn't exist"), findsOneWidget);
        expect(find.text("Couldn't load this batch"), findsNothing);
        await tester.tap(find.text('Back to codes').last);
        await tester.pumpAndSettle();
        expect(
          router.routeInformationProvider.value.uri.path,
          '/teacher/sales/codes',
        );
      });

      testWidgets('PAY-06: the back link returns to the list', (tester) async {
        final router = await _pump(tester, width: width);
        await tester.tap(_key('batch-back'));
        await tester.pumpAndSettle();
        expect(
          router.routeInformationProvider.value.uri.path,
          '/teacher/sales/codes',
        );
      });

      testWidgets('PAY-06: an error can be retried', (tester) async {
        repo.batchError = const AppError(ErrorCodes.network);
        await _pump(tester, width: width);
        expect(find.text("Couldn't load this batch"), findsOneWidget);
        repo.batchError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Spring class'), findsOneWidget);
        expect(repo.batchCalls, ['b1', 'b1']);
      });

      testWidgets('PAY-06: shows a skeleton while loading', (tester) async {
        repo.batchGate = Completer();
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: CodeBatchView(batchId: 'b1')),
          ),
        );
        await tester.pump();
        expect(find.byType(AppSkeleton), findsOneWidget);
        repo.batchGate!.complete(Success(detail()));
        await tester.pumpAndSettle();
        expect(find.byType(LoadingButton), findsWidgets);
      });
    });
  }
}
