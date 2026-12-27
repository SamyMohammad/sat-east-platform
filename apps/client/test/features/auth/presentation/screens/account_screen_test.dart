import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/theme_mode_cubit.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/device.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_enrollment.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_profile.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_state.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/device_text.dart';
import 'package:sat_east_client/features/auth/presentation/screens/account_screen.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/account_devices.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';

import 'auth_screen_harness.dart';

class _Theme extends MockCubit<ThemeMode> implements ThemeModeCubit {}

class _Account extends MockCubit<AccountState> implements AccountCubit {}

Future<void> _expandPassword(WidgetTester tester) async {
  final changePassword = find.text('Change password');
  await tester.ensureVisible(changePassword);
  await tester.tap(changePassword);
  // Not pumpAndSettle: a busy button keeps spinning.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

const _profile = MyProfile(fullName: 'Student Name', email: 's@example.com');
const _current = Device(id: 'current', label: 'Laptop', isCurrent: true);
final _other = Device(
  id: 'other',
  label: 'Phone',
  platform: 'android',
  lastSeenAt: DateTime(2026, 10, 18, 9),
);

void main() {
  late _Account account;
  late MockAuthCubit auth;
  setUp(() {
    final theme = _Theme();
    whenListen(
      theme,
      const Stream<ThemeMode>.empty(),
      initialState: ThemeMode.system,
    );
    getIt.registerSingleton<ThemeModeCubit>(theme);
    account = _Account();
    auth = mockCubit(const AuthSignedOut());
    when(account.load).thenAnswer((_) async {});
    when(() => account.changePassword(any())).thenAnswer((_) async {});
    when(() => account.removeDevice(any())).thenAnswer((_) async {});
  });

  tearDown(() => getIt.unregister<ThemeModeCubit>());

  Future<void> pump(
    WidgetTester tester,
    Size size,
    AccountState state, {
    Stream<AccountState> states = const Stream<AccountState>.empty(),
    bool accessApp = false,
    bool enablePurchase = false,
    bool? windowsApp,
    Widget? deletion,
  }) async {
    await tester.pumpWidget(const SizedBox.shrink());
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    whenListen(account, states, initialState: state);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AccountCubit>.value(value: account),
          BlocProvider<AuthCubit>.value(value: auth),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: AccountView(
              now: () => DateTime(2026, 10, 18, 12),
              accessApp: accessApp,
              enablePurchase: enablePurchase,
              windowsApp: windowsApp,
              deletion: deletion,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final (windowsApp, matcher) in [
    (true, findsOneWidget),
    (false, findsNothing),
  ]) {
    testWidgets('SEC-13: licences row, Windows app $windowsApp', (
      tester,
    ) async {
      await pump(
        tester,
        const Size(360, 800),
        AccountLoaded(_profile, const [], 2),
        windowsApp: windowsApp,
      );

      expect(find.text('Open-source licences'), matcher);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'S-34: profile sections share one scroll at ${width.toInt()} px',
      (tester) async {
        auth = mockCubit(
          const AuthSignedIn(AppUser(id: 'u1', email: 's@example.com')),
        );
        await pump(
          tester,
          Size(width, 640),
          AccountLoaded(_profile, [_current, _other], 2),
          windowsApp: true,
          deletion: const Text('Delete account'),
        );

        final details = find.text('Your details');
        final devices = find.text('Devices');
        final appearance = find.text('Appearance');
        final password = find.text('Change password');
        final licences = find.text('Open-source licences');
        final signOut = find.text('Sign out');
        final deletion = find.text('Delete account');

        expect(find.byType(SingleChildScrollView), findsOneWidget);
        expect(find.text('My account'), findsNothing);
        expect(find.byType(TextField), findsNothing);
        for (final section in [appearance, signOut, deletion]) {
          expect(
            find.ancestor(
              of: section,
              matching: find.byType(SingleChildScrollView),
            ),
            findsOneWidget,
          );
        }
        if (width == 360) {
          expect(tester.getTopLeft(details).dx, tester.getTopLeft(devices).dx);
          expect(
            tester.getTopLeft(details).dy,
            lessThan(tester.getTopLeft(devices).dy),
          );
        } else {
          expect(
            tester.getTopLeft(details).dx,
            lessThan(tester.getTopLeft(devices).dx),
          );
          expect(tester.getTopLeft(details).dy, tester.getTopLeft(devices).dy);
        }
        final lowerSections = [
          devices,
          appearance,
          password,
          licences,
          signOut,
          deletion,
        ];
        for (var i = 1; i < lowerSections.length; i++) {
          expect(
            tester.getTopLeft(lowerSections[i - 1]).dy,
            lessThan(tester.getTopLeft(lowerSections[i]).dy),
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('S-34: a password error and draft survive a layout change', (
    tester,
  ) async {
    final updates = StreamController<AccountState>();
    addTearDown(updates.close);
    await pump(
      tester,
      const Size(360, 640),
      AccountLoaded(_profile, const [], 2),
      states: updates.stream,
    );
    await _expandPassword(tester);
    final password = find.byType(TextField).first;
    await tester.ensureVisible(password);
    await tester.enterText(password, 'Password1');

    updates.add(
      AccountLoaded(
        _profile,
        const [],
        2,
        error: const AppError(ErrorCodes.network),
      ),
    );
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(password).controller?.text, 'Password1');
    expect(
      find.text('No connection. Check your internet and try again.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'SEC-13: the licences row follows the platform by default',
    (tester) async {
      await pump(
        tester,
        const Size(1280, 900),
        AccountLoaded(_profile, const [], 2),
      );

      expect(
        find.text('Open-source licences'),
        defaultTargetPlatform == TargetPlatform.windows
            ? findsOneWidget
            : findsNothing,
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.windows,
    }),
  );

  testWidgets('ADM-01: teacher account link opens teacher area', (
    tester,
  ) async {
    auth = mockCubit(
      const AuthSignedIn(
        AppUser(id: 'u1', email: 'email', role: UserRole.teacher),
      ),
    );
    whenListen(
      account,
      const Stream<AccountState>.empty(),
      initialState: AccountLoaded(_profile, const [], 2),
    );
    final router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, _) => const Scaffold(body: AccountView()),
        ),
        GoRoute(
          path: '/teacher',
          builder: (_, _) => const Text('Teacher destination'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AccountCubit>.value(value: account),
          BlocProvider<AuthCubit>.value(value: auth),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teacher area'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/teacher');
    expect(find.text('Teacher destination'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final isTeacher in [false, true]) {
    testWidgets('ADM-01: account teacher link visibility $isTeacher', (
      tester,
    ) async {
      auth = mockCubit(
        AuthSignedIn(
          AppUser(
            id: 'u1',
            email: 'email',
            role: isTeacher ? UserRole.teacher : UserRole.student,
          ),
        ),
      );
      await pump(
        tester,
        const Size(360, 800),
        AccountLoaded(_profile, const [], 2),
      );
      expect(
        find.text('Teacher area'),
        isTeacher ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('ACC-02: access app hides the teacher area tile', (tester) async {
    auth = mockCubit(
      const AuthSignedIn(
        AppUser(id: 'u1', email: 'email', role: UserRole.teacher),
      ),
    );
    await pump(
      tester,
      const Size(360, 800),
      AccountLoaded(_profile, const [], 2),
      accessApp: true,
    );
    expect(find.text('Teacher area'), findsNothing);
    expect(find.text('My orders'), findsNothing);
  });

  testWidgets('ACC-02: access app hides My orders even with purchase on', (
    tester,
  ) async {
    await pump(
      tester,
      const Size(360, 800),
      AccountLoaded(_profile, const [], 2),
      accessApp: true,
      enablePurchase: true,
    );
    expect(find.text('My orders'), findsNothing);
  });

  for (final (accessApp, contact, matcher) in [
    (true, 'mailto:teacher@example.com', findsOneWidget),
    (true, '', findsNothing),
    (false, 'mailto:teacher@example.com', findsNothing),
  ]) {
    testWidgets('ACC-02: teacher contact "$contact", access app $accessApp', (
      tester,
    ) async {
      Env.supportContactOverride = contact;
      addTearDown(() => Env.supportContactOverride = null);
      await pump(
        tester,
        const Size(360, 800),
        AccountLoaded(_profile, const [], 2),
        accessApp: accessApp,
      );

      expect(find.text('Contact your teacher'), matcher);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('AUTH-02: coming back to Profile reloads it', (tester) async {
    whenListen(
      account,
      const Stream<AccountState>.empty(),
      initialState: AccountLoaded(_profile, const [], 2),
    );
    final router = GoRouter(
      initialLocation: AppRoutes.profile,
      routes: [
        GoRoute(
          path: AppRoutes.profile,
          builder: (_, _) => Scaffold(
            body: AccountView(now: () => DateTime(2026, 10, 18, 12)),
          ),
        ),
        GoRoute(path: '/other', builder: (_, _) => const Text('other')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AccountCubit>.value(value: account),
          BlocProvider<AuthCubit>.value(value: auth),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    verifyNever(account.load);

    unawaited(router.push<void>('/other'));
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();

    verify(account.load).called(1);
  });

  for (final (name, size) in viewports) {
    testWidgets('AUTH-02: account shows enrollment dates at $name', (
      tester,
    ) async {
      final target = DateTime(2027, 3, 15);
      final expires = DateTime.utc(2027, 3, 30, 23, 30);
      await pump(
        tester,
        size,
        AccountLoaded(
          _profile,
          const [],
          2,
          enrollments: [
            MyEnrollment(
              courseId: 'sat-id',
              courseTitle: 'SAT Math',
              targetTestDate: target,
              expiresAt: expires,
              isExpired: false,
            ),
          ],
        ),
      );
      final localizations = MaterialLocalizations.of(
        tester.element(find.byType(AccountView)),
      );
      final expectedTarget = localizations.formatShortDate(target);
      final expectedExpiry = localizations.formatShortDate(expires.toLocal());

      await tester.ensureVisible(find.text('Course'));
      expect(find.text('Course'), findsOneWidget);
      expect(find.text('SAT Math'), findsOneWidget);
      expect(find.text('Test date'), findsOneWidget);
      expect(find.text(expectedTarget), findsOneWidget);
      expect(expectedTarget, contains(target.year.toString()));
      expect(find.text('Access until'), findsOneWidget);
      expect(find.text(expectedExpiry), findsOneWidget);
      expect(find.text('Access ended'), findsNothing);
      expect(
        find.text('Contact your teacher to change your test date.'),
        findsOneWidget,
      );
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(
          field.controller?.text,
          isNot(anyOf('SAT Math', expectedTarget, expectedExpiry)),
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('AUTH-02: expired enrollment without a date at $name', (
      tester,
    ) async {
      final expires = DateTime.utc(2026, 10, 17);
      await pump(
        tester,
        size,
        AccountLoaded(
          _profile,
          const [],
          2,
          enrollments: [
            MyEnrollment(
              courseId: 'sat-id',
              courseTitle: 'EST Math',
              targetTestDate: null,
              expiresAt: expires,
              isExpired: true,
            ),
          ],
        ),
      );
      final localizations = MaterialLocalizations.of(
        tester.element(find.byType(AccountView)),
      );

      await tester.ensureVisible(find.text('Course'));
      expect(find.text('EST Math'), findsOneWidget);
      expect(find.text('Access ended'), findsOneWidget);
      expect(
        find.text(localizations.formatShortDate(expires.toLocal())),
        findsOneWidget,
      );
      expect(find.text('Test date'), findsNothing);
      expect(find.text('Access until'), findsNothing);
      expect(
        find.text('Contact your teacher to change your test date.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('AUTH-02: all enrollments share one course section at $name', (
      tester,
    ) async {
      await pump(
        tester,
        size,
        AccountLoaded(
          _profile,
          const [],
          2,
          enrollments: [
            MyEnrollment(
              courseId: 'sat-id',
              courseTitle: 'SAT Math',
              targetTestDate: DateTime(2027, 3, 15),
              expiresAt: DateTime.utc(2027, 3, 30),
              isExpired: false,
            ),
            MyEnrollment(
              courseId: 'sat-id',
              courseTitle: 'EST Math',
              targetTestDate: null,
              expiresAt: DateTime.utc(2027, 4, 30),
              isExpired: true,
            ),
          ],
        ),
      );

      await tester.ensureVisible(find.text('Course'));
      expect(find.text('Course'), findsOneWidget);
      expect(find.text('SAT Math'), findsOneWidget);
      expect(find.text('EST Math'), findsOneWidget);
      expect(find.text('Test date'), findsOneWidget);
      expect(find.text('Access until'), findsOneWidget);
      expect(find.text('Access ended'), findsOneWidget);
      expect(
        find.text('Contact your teacher to change your test date.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('AUTH-02: no enrollments hides the course section at $name', (
      tester,
    ) async {
      await pump(tester, size, AccountLoaded(_profile, const [], 2));

      expect(find.text('Course'), findsNothing);
      expect(find.text('Test date'), findsNothing);
      expect(find.text('Access until'), findsNothing);
      expect(find.text('Access ended'), findsNothing);
      expect(
        find.text('Contact your teacher to change your test date.'),
        findsNothing,
      );
      expect(find.text('Student Name'), findsOneWidget);
    });

    testWidgets('S-34: saved password clears both fields at $name', (
      tester,
    ) async {
      final updates = StreamController<AccountState>();
      addTearDown(updates.close);
      await pump(
        tester,
        size,
        AccountLoaded(_profile, const [], 2),
        states: updates.stream,
      );
      await _expandPassword(tester);
      await tester.enterText(find.byType(TextField).at(0), 'Password1');
      await tester.enterText(find.byType(TextField).at(1), 'Password1');
      updates.add(AccountLoaded(_profile, const [], 2, passwordSaved: true));
      await tester.pump();
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.controller?.text, isEmpty);
      }
      expect(find.text('Password saved.'), findsOneWidget);
    });
    testWidgets('S-34: profile is read-only at $name', (tester) async {
      await pump(tester, size, AccountLoaded(_profile, [_current, _other], 2));
      expect(find.text('Your details'), findsOneWidget);
      expect(find.text('Student Name'), findsOneWidget);
      expect(find.text('s@example.com'), findsOneWidget);
      expect(
        find.text('Contact your teacher to change your name.'),
        findsOneWidget,
      );
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(
          field.controller?.text,
          isNot(anyOf('Student Name', 's@example.com')),
        );
      }
      expect(tester.takeException(), isNull);
    });
    testWidgets('AUTH-04: current device has no removal at $name', (
      tester,
    ) async {
      await pump(tester, size, AccountLoaded(_profile, [_current, _other], 2));
      await tester.ensureVisible(find.text('This device'));
      expect(find.byKey(const ValueKey('remove-device-current')), findsNothing);
      final remove = find.byKey(const ValueKey('remove-device-other'));
      await tester.ensureVisible(remove);
      expect(buttonOf(tester, remove).onPressed, isNotNull);
      expect(find.text('2 changes left. $changesComeBack'), findsOneWidget);
      expect(find.text('Last used today 09:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets('AUTH-04: zero allowance disables remove at $name', (
      tester,
    ) async {
      await pump(tester, size, AccountLoaded(_profile, [_other], 0));
      final remove = find.byKey(const ValueKey('remove-device-other'));
      await tester.ensureVisible(remove);
      expect(buttonOf(tester, remove).onPressed, isNull);
      expect(find.text('No changes left. $changesComeBack'), findsOneWidget);
      verifyNever(() => account.removeDevice(any()));
    });
    for (final confirm in [false, true]) {
      testWidgets('AUTH-04: removal confirmation $confirm at $name', (
        tester,
      ) async {
        await pump(tester, size, AccountLoaded(_profile, [_other], 2));
        final remove = find.byKey(const ValueKey('remove-device-other'));
        await tester.ensureVisible(remove);
        await tester.tap(remove);
        await tester.pumpAndSettle();
        expect(find.text('Remove Phone?'), findsOneWidget);
        expect(
          find.textContaining(
            'It will be signed out. This uses 1 of your 2 changes left. '
            '$changesComeBack',
          ),
          findsOneWidget,
        );
        verifyNever(() => account.removeDevice(any()));
        await tester.tap(
          find.descendant(
            of: find.byType(AppDialog),
            matching: find.text(confirm ? 'Remove' : 'Cancel'),
          ),
        );
        await tester.pumpAndSettle();
        if (confirm) {
          verify(() => account.removeDevice('other')).called(1);
        } else {
          verifyNever(() => account.removeDevice(any()));
        }
      });
    }
    testWidgets('ENT-08: a device shows its platform, code and first use at '
        '$name', (tester) async {
      final device = Device(
        id: '3f9a2c11-aaaa',
        label: 'Windows app',
        platform: 'windows',
        createdAt: DateTime(2026, 9, 2, 12),
      );
      await pump(tester, size, AccountLoaded(_profile, [device], 1));

      expect(find.text('Windows'), findsOneWidget);
      expect(find.text('Code 3F9A2C'), findsOneWidget);
      expect(find.text('First used 2 September 2026'), findsOneWidget);
      expect(find.text('1 change left. $changesComeBack'), findsOneWidget);
      expect(find.textContaining('windows'), findsNothing);
    });
    testWidgets('ENT-08: a removal error shows inside Devices at $name', (
      tester,
    ) async {
      await pump(
        tester,
        size,
        AccountLoaded(
          _profile,
          [_other],
          2,
          deviceError: const AppError(ErrorCodes.network),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(AccountDevices),
          matching: find.byType(AppBanner),
        ),
        findsOneWidget,
      );
      expect(find.byType(AppBanner), findsOneWidget);
    });
    testWidgets('S-34: password validation and submission at $name', (
      tester,
    ) async {
      await pump(tester, size, AccountLoaded(_profile, const [], 2));
      await _expandPassword(tester);
      final save = loadingButton('Save password');
      expect(buttonOf(tester, save).onPressed, isNull);
      await tester.enterText(find.byType(TextField).at(0), 'Password1');
      await tester.enterText(find.byType(TextField).at(1), 'Different1');
      await tester.pump();
      expect(buttonOf(tester, save).onPressed, isNull);
      await tester.enterText(find.byType(TextField).at(1), 'Password1');
      await tester.pump();
      await tester.ensureVisible(save);
      await tester.tap(save);
      verify(() => account.changePassword('Password1')).called(1);
    });
    testWidgets('S-34: busy disables account actions at $name', (tester) async {
      await pump(
        tester,
        size,
        AccountLoaded(_profile, [_other], 2, busy: true),
      );
      await _expandPassword(tester);
      expect(
        buttonOf(tester, loadingButton('Save password')).isLoading,
        isTrue,
      );
      final remove = find.byKey(const ValueKey('remove-device-other'));
      await tester.ensureVisible(remove);
      expect(buttonOf(tester, remove).onPressed, isNull);
    });
    testWidgets('S-34: loading and error retry at $name', (tester) async {
      await pump(tester, size, const AccountLoading());
      expect(find.byType(TextField), findsNothing);
      await pump(
        tester,
        size,
        const AccountError(AppError(ErrorCodes.network, 'raw failure')),
      );
      expect(
        find.text('No connection. Check your internet and try again.'),
        findsOneWidget,
      );
      expect(find.text('raw failure'), findsNothing);
      await tester.tap(loadingButton('Retry'));
      verify(account.load).called(1);
    });
    testWidgets('AUTH-04: empty devices are explicit at $name', (tester) async {
      await pump(tester, size, AccountLoaded(_profile, const [], 2));
      await tester.ensureVisible(find.text('No devices to show.'));
      expect(find.text('No devices to show.'), findsOneWidget);
    });
    testWidgets('S-34: password success copy at $name', (tester) async {
      await pump(
        tester,
        size,
        AccountLoaded(_profile, const [], 2, passwordSaved: true),
      );
      await _expandPassword(tester);
      expect(find.text('Password saved.'), findsOneWidget);
    });
    testWidgets('S-34: sign out delegates to app auth at $name', (
      tester,
    ) async {
      await pump(tester, size, AccountLoaded(_profile, const [], 2));
      final signOut = loadingButton('Sign out');
      await tester.ensureVisible(signOut);
      await tester.tap(signOut);
      verify(auth.signOut).called(1);
    });
  }

  for (final enabled in [true, false]) {
    testWidgets('PAY-10: My orders link is ${enabled ? 'shown' : 'hidden'} '
        'when purchase is ${enabled ? 'enabled' : 'disabled'}', (tester) async {
      whenListen(
        account,
        const Stream<AccountState>.empty(),
        initialState: AccountLoaded(_profile, const [], 2),
      );
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? went;
      final router = GoRouter(
        initialLocation: '/profile',
        routes: [
          GoRoute(
            path: '/profile',
            builder: (_, _) =>
                Scaffold(body: AccountView(enablePurchase: enabled)),
          ),
          GoRoute(
            path: '/orders',
            builder: (_, _) {
              went = '/orders';
              return const SizedBox.shrink();
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AccountCubit>.value(value: account),
            BlocProvider<AuthCubit>.value(value: auth),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('My orders'), enabled ? findsOneWidget : findsNothing);
      if (enabled) {
        await tester.tap(find.text('My orders'));
        await tester.pumpAndSettle();
        expect(went, '/orders');
      }
    });
  }

  testWidgets('ENT-11: a scheduled deletion tops Profile at 360 with 2x text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    whenListen(
      account,
      const Stream<AccountState>.empty(),
      initialState: AccountLoaded(_profile, const [_current], 2),
    );
    final student = mockCubit(
      const AuthSignedIn(AppUser(id: 'u1', email: 'a@b.co')),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AccountCubit>.value(value: account),
          BlocProvider<AuthCubit>.value(value: student),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: AccountView(deletionNotice: Text('scheduled notice')),
          ),
        ),
      ),
    );

    expect(
      tester.getTopLeft(find.text('scheduled notice')).dy,
      lessThan(tester.getTopLeft(find.text('Your details')).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
