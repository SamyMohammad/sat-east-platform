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
  });

  Future<void> pump(WidgetTester tester, AccountDeletionState state) async {
    whenListen(
      deletion,
      const Stream<AccountDeletionState>.empty(),
      initialState: state,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: BlocProvider<AccountDeletionCubit>.value(
              value: deletion,
              child: const AccountDeletionView(),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('A5: explains the grace period from settings', (tester) async {
    await pump(tester, const AccountDeletionLoaded(graceDays: 10));

    expect(
      find.textContaining('deleted 10 days after you ask'),
      findsOneWidget,
    );
  });

  testWidgets('A5: the delete button waits for a password', (tester) async {
    await pump(tester, const AccountDeletionLoaded(graceDays: 7));

    await tester.tap(find.text(AccountDeletionCopy.request));
    await tester.pump();
    verifyNever(() => deletion.request(any()));

    await tester.enterText(find.byType(TextField), 'Secret-1');
    await tester.pump();
    await tester.tap(find.text(AccountDeletionCopy.request));
    await tester.pump();

    verify(() => deletion.request('Secret-1')).called(1);
  });

  testWidgets('A5: a wrong password shows English copy', (tester) async {
    await pump(
      tester,
      const AccountDeletionLoaded(
        graceDays: 7,
        error: AppError(ErrorCodes.wrongPassword),
      ),
    );

    expect(find.text("That password isn't right. Try again."), findsOneWidget);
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
