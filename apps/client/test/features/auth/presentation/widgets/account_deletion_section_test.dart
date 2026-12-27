import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/theme_mode_cubit.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_profile.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_state.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_state.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/account_screen.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/account_deletion_section.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

import '../screens/auth_screen_harness.dart';

class _Deletion extends MockCubit<AccountDeletionState>
    implements AccountDeletionCubit {}

class _Account extends MockCubit<AccountState> implements AccountCubit {}

class _Theme extends MockCubit<ThemeMode> implements ThemeModeCubit {}

void main() {
  late _Deletion deletion;
  setUp(() {
    deletion = _Deletion();
    when(() => deletion.request(any())).thenAnswer((_) async {});
    when(deletion.cancel).thenAnswer((_) async {});
    when(deletion.load).thenAnswer((_) async {});
    when(deletion.dismissError).thenAnswer((_) {});
  });

  Future<void> pump(
    WidgetTester tester,
    AccountDeletionState state, {
    Stream<AccountDeletionState> states =
        const Stream<AccountDeletionState>.empty(),
    Widget? child,
  }) async {
    whenListen(deletion, states, initialState: state);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: BlocProvider<AccountDeletionCubit>.value(
              value: deletion,
              child:
                  child ??
                  AccountDeletionView(now: () => DateTime(2026, 12, 23, 12)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.text(AccountDeletionCopy.open));
    await tester.pumpAndSettle();
  }

  Finder confirm() => find.descendant(
    of: find.byType(AppDialog),
    matching: loadingButton(AccountDeletionCopy.request),
  );

  testWidgets('ENT-11: the section is collapsed until asked for', (
    tester,
  ) async {
    await pump(tester, const AccountDeletionLoaded(graceDays: 7));

    expect(find.byType(TextField), findsNothing);
    expect(find.text(AccountDeletionCopy.request), findsNothing);
  });

  testWidgets('A5: explains the grace period from settings', (tester) async {
    await pump(tester, const AccountDeletionLoaded(graceDays: 10));
    await openDialog(tester);

    expect(
      find.textContaining('deleted 10 days after you ask'),
      findsOneWidget,
    );
    expect(
      find.textContaining('it will be deleted on 2 January 2027'),
      findsOneWidget,
    );
  });

  testWidgets('A5: the delete button waits for a password', (tester) async {
    await pump(tester, const AccountDeletionLoaded(graceDays: 7));
    await openDialog(tester);

    expect(tester.widget<LoadingButton>(confirm()).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Secret-1');
    await tester.pump();
    await tester.tap(confirm());
    await tester.pump();

    verify(() => deletion.request('Secret-1')).called(1);
  });

  testWidgets('ENT-11: Enter in the password field does not delete', (
    tester,
  ) async {
    await pump(tester, const AccountDeletionLoaded(graceDays: 7));
    await openDialog(tester);
    await tester.enterText(find.byType(TextField), 'Secret-1');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    verifyNever(() => deletion.request(any()));
  });

  testWidgets('A5: a wrong password shows English copy', (tester) async {
    await pump(
      tester,
      const AccountDeletionLoaded(
        graceDays: 7,
        error: AppError(ErrorCodes.wrongPassword),
      ),
    );
    await openDialog(tester);

    expect(find.text("That password isn't right. Try again."), findsOneWidget);
  });

  testWidgets('ENT-11: the dialog closes once the deletion is scheduled', (
    tester,
  ) async {
    final states = StreamController<AccountDeletionState>();
    addTearDown(states.close);
    await pump(
      tester,
      const AccountDeletionLoaded(graceDays: 7),
      states: states.stream,
    );
    await openDialog(tester);

    states.add(
      AccountDeletionLoaded(graceDays: 7, scheduledFor: DateTime(2027)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppDialog), findsNothing);
  });

  testWidgets('ENT-11: an unknown outcome closes the dialog on Try again', (
    tester,
  ) async {
    final states = StreamController<AccountDeletionState>();
    addTearDown(states.close);
    await pump(
      tester,
      const AccountDeletionLoaded(graceDays: 7),
      states: states.stream,
    );
    await openDialog(tester);

    states.add(
      const AccountDeletionLoadError(AppError(ErrorCodes.network)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppDialog), findsNothing);
    await tester.tap(find.text('Try again'));
    verify(deletion.load).called(1);
  });

  testWidgets('ENT-11: the dialog cannot be left while deleting', (
    tester,
  ) async {
    final states = StreamController<AccountDeletionState>();
    addTearDown(states.close);
    await pump(
      tester,
      const AccountDeletionLoaded(graceDays: 7),
      states: states.stream,
    );
    await openDialog(tester);
    states.add(const AccountDeletionLoaded(graceDays: 7, busy: true));
    await tester.pump();

    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(AppDialog), findsOneWidget);
    expect(
      tester.widget<LoadingButton>(loadingButton('Cancel')).onPressed,
      isNull,
    );
  });

  testWidgets('ENT-11: the top notice shows a scheduled deletion', (
    tester,
  ) async {
    await pump(
      tester,
      AccountDeletionLoaded(
        graceDays: 7,
        scheduledFor: DateTime(2026, 12, 23, 12),
      ),
      child: const AccountDeletionNotice(),
    );

    expect(find.textContaining('deleted on 23 December 2026'), findsOneWidget);
    await tester.tap(find.text(AccountDeletionCopy.cancel));
    await tester.pump();

    verify(deletion.cancel).called(1);
  });

  testWidgets('ENT-11: no notice when nothing is scheduled', (tester) async {
    await pump(
      tester,
      const AccountDeletionLoaded(graceDays: 7),
      child: const AccountDeletionNotice(),
    );

    expect(find.byType(AppBanner), findsNothing);
  });

  testWidgets('A5: a scheduled deletion shows its date and cancels', (
    tester,
  ) async {
    await pump(
      tester,
      AccountDeletionLoaded(
        graceDays: 7,
        scheduledFor: DateTime(2026, 12, 23, 12),
      ),
    );

    expect(find.textContaining('deleted on 23 December 2026'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text(AccountDeletionCopy.cancel));
    await tester.pump();

    verify(deletion.cancel).called(1);
  });

  testWidgets('A5: a load error offers a retry', (tester) async {
    await pump(
      tester,
      const AccountDeletionLoadError(AppError(ErrorCodes.network)),
    );

    await tester.tap(find.text('Try again'));
    await tester.pump();

    verify(deletion.load).called(1);
  });

  group('A5: My account slot', () {
    late _Account account;
    setUp(() {
      final theme = _Theme();
      whenListen(
        theme,
        const Stream<ThemeMode>.empty(),
        initialState: ThemeMode.system,
      );
      getIt.registerSingleton<ThemeModeCubit>(theme);
      account = _Account();
      when(account.load).thenAnswer((_) async {});
      whenListen(
        account,
        const Stream<AccountState>.empty(),
        initialState: AccountLoaded(
          const MyProfile(fullName: 'Student Name', email: 's@example.com'),
          const [],
          2,
        ),
      );
    });
    tearDown(() => getIt.unregister<ThemeModeCubit>());

    Future<void> pumpAccount(WidgetTester tester, UserRole role) async {
      tester.view.physicalSize = const Size(1280, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = mockCubit(
        AuthSignedIn(AppUser(id: 'u1', email: 'email', role: role)),
      );
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AccountCubit>.value(value: account),
            BlocProvider<AuthCubit>.value(value: auth),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: AccountView(deletion: Text('deletion slot')),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('A5: students see the delete section', (tester) async {
      await pumpAccount(tester, UserRole.student);

      expect(find.text('deletion slot'), findsOneWidget);
    });

    for (final role in [UserRole.teacher, UserRole.assistant]) {
      testWidgets('A5: ${role.name} does not see the delete section', (
        tester,
      ) async {
        await pumpAccount(tester, role);

        expect(find.text('deletion slot'), findsNothing);
      });
    }
  });
}
