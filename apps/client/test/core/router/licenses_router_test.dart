import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/licenses/windows_licenses.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/theme_mode_cubit.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_devices.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_profile.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/auth/domain/repositories/device_repository.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_state.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_state.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/account_screen.dart';
import 'package:sat_east_client/shared/widgets/app_shell/shell_header.dart';

import '../../features/auth/presentation/screens/auth_screen_harness.dart';

class _Theme extends MockCubit<ThemeMode> implements ThemeModeCubit {}

class _Account extends MockCubit<AccountState> implements AccountCubit {}

class _AccountAuth extends Mock implements AuthRepository {}

class _AccountDevices extends Mock implements DeviceRepository {}

class _Deletion extends MockCubit<AccountDeletionState>
    implements AccountDeletionCubit {}

const _student = AuthSignedIn(AppUser(id: 'u1', email: 'a@b.co'));

/// In memory: real asset I/O would not finish in the tester's fake async zone.
class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(Uint8List.fromList('text of $key'.codeUnits));
}

const _row = 'Open-source licences';

Future<GoRouter> _pump(
  WidgetTester tester, {
  required String location,
  bool windowsApp = true,
  AuthState state = _student,
  Size size = const Size(1280, 900),
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = mockCubit(state);
  final refresh = ValueNotifier(0);
  addTearDown(refresh.dispose);
  final router = createRouter(
    initialLocation: location,
    includeGallery: false,
    includePurchase: false,
    accessApp: true,
    windowsApp: windowsApp,
    auth: auth,
    refresh: refresh,
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    BlocProvider<AuthCubit>.value(
      value: auth,
      child: MaterialApp.router(
        theme: theme ?? AppTheme.light(),
        routerConfig: router,
      ),
    ),
  );
  await _settle(tester);
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return router;
}

// Not pumpAndSettle: the licence page keeps a spinner while it collects.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

void main() {
  setUpAll(preloadDeferredRoutes);

  setUp(() {
    // The framework's own collector decompresses NOTICES on another isolate,
    // which never completes in the tester's fake async zone.
    LicenseRegistry.reset();
    final theme = _Theme();
    whenListen(
      theme,
      const Stream<ThemeMode>.empty(),
      initialState: ThemeMode.system,
    );
    getIt
      ..registerSingleton<Captcha>(const NoCaptcha())
      ..registerSingleton<ThemeModeCubit>(theme)
      ..registerFactory<AccountCubit>(() {
        final cubit = _Account();
        whenListen(
          cubit,
          const Stream<AccountState>.empty(),
          initialState: AccountLoaded(
            const MyProfile(fullName: 'Student Name', email: 's@example.com'),
            const [],
            2,
          ),
        );
        when(cubit.load).thenAnswer((_) async {});
        when(cubit.close).thenAnswer((_) async {});
        return cubit;
      })
      // The profile screen also builds the "Delete account" section.
      ..registerFactory<AccountDeletionCubit>(() {
        final cubit = _Deletion();
        whenListen(
          cubit,
          const Stream<AccountDeletionState>.empty(),
          initialState: const AccountDeletionLoading(),
        );
        when(cubit.load).thenAnswer((_) async {});
        when(cubit.close).thenAnswer((_) async {});
        return cubit;
      });
  });

  tearDown(getIt.reset);

  testWidgets(
    'S-34: F5 preserves the password draft during refresh',
    (tester) async {
      const profile = MyProfile(
        fullName: 'Student Name',
        email: 's@example.com',
      );
      final auth = _AccountAuth();
      final devices = _AccountDevices();
      final refresh = Completer<Result<MyProfile>>();
      var loads = 0;
      when(auth.getMyProfile).thenAnswer(
        (_) => ++loads == 1
            ? Future.value(const Success(profile))
            : refresh.future,
      );
      when(auth.listMyEnrollments).thenAnswer((_) async => const Success([]));
      when(devices.listMine).thenAnswer(
        (_) async => Success(MyDevices(devices: const [], changesLeft: 2)),
      );
      await getIt.unregister<AccountCubit>();
      getIt.registerFactory<AccountCubit>(() => AccountCubit(auth, devices));
      await _pump(tester, location: AppRoutes.profile);
      final changePassword = find.text('Change password');
      await tester.ensureVisible(changePassword);
      await tester.tap(changePassword);
      await _settle(tester);
      final password = find.byType(EditableText).first;
      await tester.ensureVisible(password);
      await tester.enterText(password, 'draft password');
      await tester.sendKeyEvent(LogicalKeyboardKey.f5);
      await tester.pump();
      expect(loads, 2);
      expect(
        tester.widget<EditableText>(password).controller.text,
        'draft password',
      );
      refresh.complete(const Success(profile));
      await _settle(tester);
      expect(
        tester.widget<EditableText>(password).controller.text,
        'draft password',
      );
      when(
        auth.getMyProfile,
      ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
      await tester.sendKeyEvent(LogicalKeyboardKey.f5);
      await _settle(tester);
      expect(
        tester.widget<EditableText>(password).controller.text,
        'draft password',
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  for (final size in [const Size(360, 800), const Size(1280, 900)]) {
    for (final (name, theme) in [
      ('light', AppTheme.light()),
      ('dark', AppTheme.dark()),
    ]) {
      testWidgets(
        'SEC-13: a student opens the licences and goes back '
        '(${size.width.toInt()} px, $name)',
        (tester) async {
          final router = await _pump(
            tester,
            location: AppRoutes.profile,
            size: size,
            theme: theme,
          );

          await tester.ensureVisible(find.text(_row));
          await tester.tap(find.text(_row));
          await _settle(tester);

          expect(_path(router), AppRoutes.licenses);
          expect(find.byType(LicensePage), findsOneWidget);
          expect(find.text('Licences'), findsOneWidget);

          expect(find.byType(ShellHeader), findsNothing);
          expect(find.byType(BackButton), findsOneWidget);
          await tester.tap(find.byType(BackButton));
          await _settle(tester);

          expect(_path(router), AppRoutes.profile);
          expect(find.byType(AccountView), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
        // The row follows the platform, like the route does by default.
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
      );
    }
  }

  for (final size in [const Size(360, 800), const Size(1280, 900)]) {
    testWidgets(
      'SEC-13: the page lists the FFmpeg notice (${size.width.toInt()} px)',
      (tester) async {
        registerWindowsLicenses(
          reporter: const NoopErrorReporter(),
          bundle: _Bundle(),
        );

        await _pump(tester, location: AppRoutes.licenses, size: size);
        // Wide layout: the list entry, then the open detail pane's title.
        await tester.tap(find.text('FFmpeg').first);
        await _settle(tester);

        expect(
          find.text('text of assets/licenses/ffmpeg-notice.txt'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('SEC-13: signed out, the licences send to sign-in', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      location: AppRoutes.licenses,
      state: const AuthSignedOut(),
    );

    expect(_path(router), AppRoutes.signIn);
    expect(find.byType(LicensePage), findsNothing);
  });

  testWidgets('SEC-13: there is no licences route off Windows', (tester) async {
    await _pump(tester, location: AppRoutes.licenses, windowsApp: false);

    expect(find.byType(LicensePage), findsNothing);
  });
}
