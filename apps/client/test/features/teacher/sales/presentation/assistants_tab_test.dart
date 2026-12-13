import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/assistants_tab.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

import '../sales_fixtures.dart';

late FakeSalesRepository repo;

Future<void> _pump(WidgetTester tester, {required double width}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: AssistantsTab()),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _email() => find.descendant(
  of: find.byKey(const Key('assistant-email')),
  matching: find.byType(TextField),
);
Finder _add() => find.byKey(const Key('assistant-add'));

// The button is not full width on wide screens, so tap its label.
Finder _addLabel() =>
    find.descendant(of: _add(), matching: find.text('Add assistant'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    repo = FakeSalesRepository()..assistants = [assistant()];
    registerSalesFakes(repository: repo);
  });
  tearDown(unregisterSalesFakes);

  for (final width in [360.0, 1280.0]) {
    group('ADM-08 at ${width.toInt()}', () {
      testWidgets('ADM-08: explains the role and lists assistants', (
        tester,
      ) async {
        await _pump(tester, width: width);
        expect(
          find.textContaining('Assistants can review payment requests only'),
          findsOneWidget,
        );
        expect(find.text('Omar Hassan'), findsOneWidget);
        expect(find.text('omar@example.com'), findsOneWidget);
        expect(find.textContaining('Since '), findsOneWidget);
        expect(
          find.byKey(const Key('assistant-remove-u1')),
          findsOneWidget,
        );
      });

      testWidgets('ADM-08: shows a skeleton while loading', (tester) async {
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: AssistantsTab()),
          ),
        );
        // The first frame is before the fake repository answered.
        expect(find.byType(AppSkeleton), findsOneWidget);
        expect(find.text('Omar Hassan'), findsNothing);
        await tester.pumpAndSettle();
        expect(find.byType(AppSkeleton), findsNothing);
      });

      testWidgets('ADM-08: shows the empty state', (tester) async {
        repo.assistants = [];
        await _pump(tester, width: width);
        expect(find.text('No assistants yet'), findsOneWidget);
        expect(_add(), findsOneWidget);
      });

      testWidgets('ADM-08: shows an error and retries', (tester) async {
        repo.assistantsError = const AppError(ErrorCodes.network);
        await _pump(tester, width: width);
        expect(find.text("Couldn't load assistants"), findsOneWidget);
        expect(
          tester.widget<LoadingButton>(_add()).onPressed,
          isNull,
          reason: 'no adding while the list is unknown',
        );
        repo.assistantsError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Omar Hassan'), findsOneWidget);
      });

      testWidgets('ADM-08: adds an assistant by email', (tester) async {
        await _pump(tester, width: width);
        repo.assistants = [
          assistant(),
          assistant(id: 'u2', name: '', email: 'new@example.com'),
        ];
        await tester.enterText(_email(), ' new@example.com ');
        await _tap(tester, _addLabel());
        expect(repo.assistantSets.single, ('new@example.com', true));
        expect(find.text('Assistant added'), findsOneWidget);
        expect(find.text('new@example.com'), findsOneWidget);
        expect(tester.widget<TextField>(_email()).controller!.text, isEmpty);
      });

      testWidgets('ADM-08: an invalid email is not sent', (tester) async {
        await _pump(tester, width: width);
        await tester.enterText(_email(), 'nope');
        await _tap(tester, _addLabel());
        expect(repo.assistantSets, isEmpty);
        expect(find.text('Enter a valid email address.'), findsOneWidget);
      });

      testWidgets('ADM-08: an unknown account shows its message', (
        tester,
      ) async {
        repo.setAssistantResult = const Failure(
          AppError(ErrorCodes.studentNotFound),
        );
        await _pump(tester, width: width);
        await tester.enterText(_email(), 'ghost@example.com');
        await _tap(tester, _addLabel());
        expect(find.text('No account with that email'), findsOneWidget);
        expect(
          tester.widget<TextField>(_email()).controller!.text,
          'ghost@example.com',
        );
      });

      testWidgets('ADM-08: a teacher account cannot be an assistant', (
        tester,
      ) async {
        repo.setAssistantResult = const Failure(AppError(ErrorCodes.forbidden));
        await _pump(tester, width: width);
        await tester.enterText(_email(), 'boss@example.com');
        await _tap(tester, _addLabel());
        expect(find.text("That account can't be an assistant"), findsOneWidget);
      });

      testWidgets('ADM-08: remove asks first and can be cancelled', (
        tester,
      ) async {
        await _pump(tester, width: width);
        await _tap(tester, find.byKey(const Key('assistant-remove-u1')));
        expect(find.text('Remove this assistant?'), findsOneWidget);
        expect(
          find.textContaining('Omar Hassan will lose access'),
          findsOneWidget,
        );
        await _tap(tester, find.text('Cancel'));
        expect(repo.assistantSets, isEmpty);
        expect(find.text('Omar Hassan'), findsOneWidget);
      });

      testWidgets('ADM-08: confirming removes the assistant', (tester) async {
        await _pump(tester, width: width);
        repo.assistants = [];
        await _tap(tester, find.byKey(const Key('assistant-remove-u1')));
        await _tap(tester, find.byKey(const Key('assistant-remove-confirm')));
        expect(repo.assistantSets.single, ('omar@example.com', false));
        expect(find.text('Assistant removed'), findsOneWidget);
        expect(find.text('Omar Hassan'), findsNothing);
        expect(find.text('No assistants yet'), findsOneWidget);
      });

      testWidgets('ADM-08: a failed removal keeps the row and says why', (
        tester,
      ) async {
        repo.setAssistantResult = const Failure(AppError(ErrorCodes.network));
        await _pump(tester, width: width);
        await _tap(tester, find.byKey(const Key('assistant-remove-u1')));
        await _tap(tester, find.byKey(const Key('assistant-remove-confirm')));
        expect(find.text('Omar Hassan'), findsOneWidget);
        expect(
          find.text('Check your connection and try again.'),
          findsOneWidget,
        );
      });
    });
  }
}
