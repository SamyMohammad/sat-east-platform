import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/app.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/auth_refresh.dart';
import 'package:sat_east_client/core/router/return_path.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/device.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/check_inbox_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_in_screen.dart';
import 'package:sat_east_client/features/course_map/presentation/screens/course_map_screen.dart';
import 'package:sat_east_client/features/design_gallery/presentation/gallery_screen.dart';
import 'package:sat_east_client/shared/widgets/app_splash.dart';

import '../../features/auth/presentation/screens/auth_screen_harness.dart';

import 'fake_course_map_cubit.dart';
import 'fake_home_cubit.dart';

const _user = AppUser(id: 'u1', email: 'a@b.co');
const _device = Device(id: 'd1', platform: 'web', label: 'Chrome on Windows');

const _unknown = AuthUnknown();
const _busy = AuthBusy();
const _signedOut = AuthSignedOut();
const _confirmation = AuthConfirmationSent('a@b.co');
const _gate = AuthDeviceGate(devices: [_device], changesLeft: 1);
const _signedIn = AuthSignedIn(_user);

/// A mock cubit whose state and stream can change during a test.
class _MockSecureScreenCubit extends MockCubit<SecureScreenState>
    implements SecureScreenCubit {}

class _Harness {
  _Harness(AuthState initial) : current = initial {
    cubit = mockCubit(initial);
    when(() => cubit.state).thenAnswer((_) => current);
    when(() => cubit.stream).thenAnswer((_) => _controller.stream);
  }

  late final MockAuthCubit cubit;
  AuthState current;
  final _controller = StreamController<AuthState>.broadcast();

  void emit(AuthState state) {
    current = state;
    _controller.add(state);
  }

  Future<void> close() => _controller.close();
}

Future<void> _pumpFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

Future<GoRouter> _pump(
  WidgetTester tester,
  _Harness harness,
  String location,
  double width, {
  bool includeGallery = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  addTearDown(tester.view.reset);
  final router = createRouter(
    initialLocation: location,
    includeGallery: includeGallery,
    auth: harness.cubit,
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    await harness.close();
  });
  await tester.pumpWidget(
    BlocProvider<AuthCubit>.value(
      value: harness.cubit,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
      ),
    ),
  );
  await _pumpFrames(tester);
  return router;
}

void main() {
  setUp(() => getIt.registerSingleton<Captcha>(const NoCaptcha()));
  tearDown(() => getIt.unregister<Captcha>());

  setUp(registerFakeHomeCubit);
  tearDown(unregisterFakeHomeCubit);
  setUp(registerFakeCourseMapCubit);
  tearDown(unregisterFakeCourseMapCubit);

  // (state, start location, expected location)
  final rules = <(String, AuthState, String, String)>[
    ('Unknown stays on /', _unknown, AppRoutes.home, AppRoutes.home),
    (
      'Unknown stays on /sign-in',
      _unknown,
      AppRoutes.signIn,
      AppRoutes.signIn,
    ),
    ('Busy stays on /courses', _busy, AppRoutes.courses, AppRoutes.courses),
    ('Busy stays on /sign-in', _busy, AppRoutes.signIn, AppRoutes.signIn),
    ('SignedOut / -> sign-in', _signedOut, AppRoutes.home, AppRoutes.signIn),
    (
      'SignedOut /courses -> sign-in',
      _signedOut,
      AppRoutes.courses,
      AppRoutes.signIn,
    ),
    (
      'SignedOut stays on /sign-in',
      _signedOut,
      AppRoutes.signIn,
      AppRoutes.signIn,
    ),
    (
      'SignedOut stays on /sign-up',
      _signedOut,
      AppRoutes.signUp,
      AppRoutes.signUp,
    ),
    (
      'SignedOut /check-inbox -> sign-in',
      _signedOut,
      AppRoutes.checkInbox,
      AppRoutes.signIn,
    ),
    (
      'SignedOut /devices -> sign-in',
      _signedOut,
      AppRoutes.devices,
      AppRoutes.signIn,
    ),
    (
      'ConfirmationSent / -> check-inbox',
      _confirmation,
      AppRoutes.home,
      AppRoutes.checkInbox,
    ),
    (
      'ConfirmationSent /sign-in -> check-inbox',
      _confirmation,
      AppRoutes.signIn,
      AppRoutes.checkInbox,
    ),
    (
      'ConfirmationSent stays on /check-inbox',
      _confirmation,
      AppRoutes.checkInbox,
      AppRoutes.checkInbox,
    ),
    ('DeviceGate / -> devices', _gate, AppRoutes.home, AppRoutes.devices),
    (
      'DeviceGate /sign-in -> devices',
      _gate,
      AppRoutes.signIn,
      AppRoutes.devices,
    ),
    (
      'DeviceGate stays on /devices',
      _gate,
      AppRoutes.devices,
      AppRoutes.devices,
    ),
    (
      'SignedIn /sign-in -> home',
      _signedIn,
      AppRoutes.signIn,
      AppRoutes.home,
    ),
    (
      'SignedIn /sign-up -> home',
      _signedIn,
      AppRoutes.signUp,
      AppRoutes.home,
    ),
    (
      'SignedIn /check-inbox -> home',
      _signedIn,
      AppRoutes.checkInbox,
      AppRoutes.home,
    ),
    (
      'SignedIn /devices -> home',
      _signedIn,
      AppRoutes.devices,
      AppRoutes.home,
    ),
    ('SignedIn stays on /', _signedIn, AppRoutes.home, AppRoutes.home),
    (
      'SignedIn stays on /courses',
      _signedIn,
      AppRoutes.courses,
      AppRoutes.courses,
    ),
  ];

  for (final width in [360.0, 1280.0]) {
    for (final path in [
      AppRoutes.home,
      AppRoutes.topic('test'),
      AppRoutes.signIn,
      AppRoutes.forgotPassword,
      AppRoutes.gallery,
      AppRoutes.resetPassword,
    ]) {
      testWidgets('AUTH-06: recovery guards $path at $width', (tester) async {
        final router = await _pump(
          tester,
          _Harness(const AuthRecovery()),
          path,
          width,
          includeGallery: true,
        );
        expect(_path(router), AppRoutes.resetPassword);
        expect(tester.takeException(), isNull);
      });
    }
    for (final path in [AppRoutes.forgotPassword, AppRoutes.resetPassword]) {
      testWidgets('S-03: signed out allows $path at $width', (tester) async {
        final router = await _pump(tester, _Harness(_signedOut), path, width);
        expect(_path(router), path);
        expect(tester.takeException(), isNull);
      });
    }
    testWidgets('AUTH-06: expired reset redirects to forgot at $width', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _Harness(
          const AuthSignedOut(
            error: AppError(ErrorCodes.linkExpired),
          ),
        ),
        AppRoutes.resetPassword,
        width,
      );
      expect(_path(router), AppRoutes.forgotPassword);
      expect(
        find.text('This link has expired. Request a new one.'),
        findsOneWidget,
      );
      expect(find.text('Choose a new password'), findsNothing);
    });
    testWidgets('AUTH-06: late recovery refreshes the signed-out route', (
      tester,
    ) async {
      final harness = _Harness(_signedOut);
      final router = await _pump(tester, harness, AppRoutes.signIn, width);
      harness.emit(const AuthRecovery());
      await _pumpFrames(tester);
      expect(_path(router), AppRoutes.resetPassword);
    });
    group('P1-2: auth redirect at $width', () {
      for (final (title, state, start, expected) in rules) {
        testWidgets('P1-2: $title', (tester) async {
          final router = await _pump(tester, _Harness(state), start, width);

          expect(_path(router), expected);
          expect(tester.takeException(), isNull);
        });
      }
    });
  }

  group('P1-2: auth redirect has no loop', () {
    testWidgets('P1-2: signed in at /sign-in lands on / and stays', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _Harness(_signedIn),
        AppRoutes.signIn,
        1280,
      );
      await _pumpFrames(tester);

      expect(_path(router), AppRoutes.home);
      expect(tester.takeException(), isNull);
    });

    testWidgets('P1-2: signed out at / lands on /sign-in and stays', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _Harness(_signedOut),
        AppRoutes.home,
        1280,
      );
      await _pumpFrames(tester);

      expect(_path(router), AppRoutes.signIn);
      expect(tester.takeException(), isNull);
    });
  });

  group('P1-2: /gallery is exempt from redirects', () {
    final states = <String, AuthState>{
      'signed out': _signedOut,
      'confirmation sent': _confirmation,
      'device gate': _gate,
    };
    for (final entry in states.entries) {
      testWidgets('P1-2: reachable while ${entry.key}', (tester) async {
        final router = await _pump(
          tester,
          _Harness(entry.value),
          AppRoutes.gallery,
          1280,
          includeGallery: true,
        );

        expect(_path(router), AppRoutes.gallery);
        expect(find.byType(GalleryScreen), findsOneWidget);
      });
    }
  });

  group('P1-2: auth state changes refresh the router', () {
    testWidgets('P1-2: sign in moves /sign-in to /', (tester) async {
      final harness = _Harness(_signedOut);
      final router = await _pump(tester, harness, AppRoutes.signIn, 1280);
      expect(_path(router), AppRoutes.signIn);

      harness.emit(_signedIn);
      await _pumpFrames(tester);

      expect(_path(router), AppRoutes.home);
    });

    testWidgets('P1-2: sign out moves / to /sign-in', (tester) async {
      final harness = _Harness(_signedIn);
      final router = await _pump(tester, harness, AppRoutes.home, 1280);
      expect(_path(router), AppRoutes.home);

      harness.emit(_signedOut);
      await _pumpFrames(tester);

      expect(_path(router), AppRoutes.signIn);
    });

    testWidgets('P1-2: device limit moves /sign-in to /devices', (
      tester,
    ) async {
      final harness = _Harness(_signedOut);
      final router = await _pump(tester, harness, AppRoutes.signIn, 1280);

      harness.emit(_gate);
      await _pumpFrames(tester);

      expect(_path(router), AppRoutes.devices);
    });

    testWidgets('P1-2: confirmation sent moves /sign-up to /check-inbox', (
      tester,
    ) async {
      final harness = _Harness(_signedOut);
      final router = await _pump(tester, harness, AppRoutes.signUp, 1280);
      expect(_path(router), AppRoutes.signUp);

      harness.emit(_confirmation);
      await _pumpFrames(tester);

      expect(_path(router), AppRoutes.checkInbox);
    });

    testWidgets('P1-2: Busy does not move the user', (tester) async {
      final harness = _Harness(_signedOut);
      final router = await _pump(tester, harness, AppRoutes.signUp, 1280);

      harness.emit(_busy);
      await _pumpFrames(tester);

      expect(_path(router), AppRoutes.signUp);
    });
  });

  group('P1-2: shell splash while auth is unknown', () {
    for (final entry in {'unknown': _unknown, 'busy': _busy}.entries) {
      testWidgets('P1-2: ${entry.key} at /courses shows splash only', (
        tester,
      ) async {
        await _pump(tester, _Harness(entry.value), AppRoutes.courses, 1280);

        expect(find.byType(AppSplash), findsOneWidget);
        expect(find.byType(CourseMapScreen), findsNothing);
      });
    }

    testWidgets('P1-2: signed in replaces the splash with the shell', (
      tester,
    ) async {
      final harness = _Harness(_unknown);
      await _pump(tester, harness, AppRoutes.courses, 1280);
      expect(find.byType(AppSplash), findsOneWidget);

      harness.emit(_signedIn);
      await _pumpFrames(tester);

      expect(find.byType(AppSplash), findsNothing);
      expect(find.byType(CourseMapScreen), findsOneWidget);
    });
  });

  group('P1-2: GoRouterRefreshStream', () {
    test('P1-2: notifies once per stream event', () async {
      final controller = StreamController<int>.broadcast();
      addTearDown(controller.close);
      final notifier = GoRouterRefreshStream(controller.stream);
      addTearDown(notifier.dispose);
      var count = 0;
      notifier.addListener(() => count++);

      controller
        ..add(1)
        ..add(2);
      await pumpEventQueue();

      expect(count, 2);
    });

    test('P1-2: cancels its subscription on dispose', () async {
      final controller = StreamController<int>.broadcast();
      addTearDown(controller.close);
      final notifier = GoRouterRefreshStream(controller.stream);
      var count = 0;
      notifier.addListener(() => count++);
      expect(controller.hasListener, isTrue);

      notifier.dispose();
      controller.add(1);
      await pumpEventQueue();

      expect(controller.hasListener, isFalse);
      expect(count, 0);
    });
  });

  group('P1-2: check inbox exit', () {
    testWidgets('P1-2: Back to sign in lands on /sign-in under the guard', (
      tester,
    ) async {
      final harness = _Harness(_confirmation);
      when(harness.cubit.acknowledgeConfirmation).thenAnswer((_) async {
        harness.emit(_signedOut);
      });
      final router = await _pump(tester, harness, AppRoutes.checkInbox, 1280);
      expect(_path(router), AppRoutes.checkInbox);
      expect(find.byType(CheckInboxScreen), findsOneWidget);

      await tester.tap(find.text('Back to sign in'));
      await _pumpFrames(tester);

      expect(_path(router), AppRoutes.signIn);
      expect(find.byType(SignInScreen), findsOneWidget);
    });
  });

  group('P1-2: gallery gate', () {
    testWidgets('P1-2: /gallery redirects to sign-in when not routed', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        _Harness(_signedOut),
        AppRoutes.gallery,
        1280,
      );

      expect(_path(router), AppRoutes.signIn);
    });
  });

  group('P1-2: App wiring', () {
    testWidgets('P1-2: renders SignInScreen with the cubit provided', (
      tester,
    ) async {
      final harness = _Harness(_signedOut);
      addTearDown(harness.close);

      await tester.pumpWidget(App(auth: harness.cubit));
      await _pumpFrames(tester);

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('P1-2: resuming the app runs one device check', (
      tester,
    ) async {
      final harness = _Harness(_signedOut);
      addTearDown(harness.close);
      await tester.pumpWidget(App(auth: harness.cubit));
      await _pumpFrames(tester);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      verify(harness.cubit.checkDevice).called(1);
    });

    testWidgets('SEC-13: resuming the app re-checks capture protection', (
      tester,
    ) async {
      final harness = _Harness(_signedOut);
      addTearDown(harness.close);
      final secure = _MockSecureScreenCubit();
      await tester.pumpWidget(App(auth: harness.cubit, secureScreen: secure));
      await _pumpFrames(tester);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      verify(secure.recheck).called(1);
    });

    testWidgets('P1-2: disposing the app leaves no listener on the cubit', (
      tester,
    ) async {
      final harness = _Harness(_signedOut);
      addTearDown(harness.close);
      await tester.pumpWidget(App(auth: harness.cubit));
      await _pumpFrames(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(harness._controller.hasListener, isFalse);
    });
  });

  group('ENT-02: offline guard', () {
    const offline = AuthOffline();
    String? to(AuthState state, String path, {bool accessApp = false}) =>
        authRedirect(
          state,
          path,
          galleryEnabled: false,
          purchaseEnabled: false,
          accessApp: accessApp,
        );

    for (final path in [
      AppRoutes.home,
      AppRoutes.courses,
      AppRoutes.topic('t1'),
      AppRoutes.profile,
      AppRoutes.catalogue,
      AppRoutes.signIn,
      AppRoutes.devices,
      AppRoutes.teacher,
    ]) {
      test('ENT-02: offline, $path goes to the offline page', () {
        expect(to(offline, path), AppRoutes.offline);
      });
    }

    test('ENT-02: offline, the offline page stays', () {
      expect(to(offline, AppRoutes.offline), isNull);
    });

    test('ENT-02: leaving offline follows the new state', () {
      expect(to(_signedIn, AppRoutes.offline), AppRoutes.home);
      expect(
        to(_signedIn, AppRoutes.offline, accessApp: true),
        AppRoutes.home,
      );
      expect(to(_signedOut, AppRoutes.offline), AppRoutes.signIn);
      expect(to(_gate, AppRoutes.offline), AppRoutes.devices);
    });

    test('ENT-02: a checkout return path survives the retry screen', () {
      const buy = '/catalogue/sat/buy';
      String? buying(AuthState state, String path, {String? from}) =>
          authRedirect(
            state,
            path,
            galleryEnabled: false,
            purchaseEnabled: true,
            from: from,
          );
      final waiting = withReturnTo(AppRoutes.offline, buy);

      expect(buying(offline, buy), waiting);
      expect(buying(offline, AppRoutes.signIn, from: buy), waiting);
      expect(buying(_signedIn, AppRoutes.offline, from: buy), buy);
      expect(
        buying(_signedOut, AppRoutes.offline, from: buy),
        withReturnTo(AppRoutes.signIn, buy),
      );
      expect(buying(offline, AppRoutes.offline, from: buy), isNull);
      // Through the device-limit gate too.
      final gate = withReturnTo(AppRoutes.devices, buy);
      expect(buying(_gate, AppRoutes.offline, from: buy), gate);
      expect(buying(_gate, AppRoutes.signIn, from: buy), gate);
      expect(buying(_gate, buy), gate);
      expect(buying(_gate, AppRoutes.devices, from: buy), isNull);
      expect(buying(_gate, '/profile'), AppRoutes.devices);
      expect(
        buying(_signedIn, AppRoutes.devices, from: 'https://evil.example'),
        AppRoutes.home,
      );
      expect(buying(_signedIn, AppRoutes.devices, from: buy), buy);
      expect(
        buying(_signedOut, AppRoutes.devices, from: buy),
        withReturnTo(AppRoutes.signIn, buy),
      );
      expect(
        buying(_signedIn, AppRoutes.offline, from: '/profile'),
        AppRoutes.home,
      );
    });

    testWidgets('ENT-02: the offline page offers Retry and Sign out', (
      tester,
    ) async {
      final harness = _Harness(offline);
      when(harness.cubit.start).thenAnswer((_) async {});
      final router = await _pump(tester, harness, AppRoutes.home, 360);

      expect(_path(router), AppRoutes.offline);
      expect(find.text("Couldn't connect."), findsOneWidget);
      expect(
        find.text(
          "You're still signed in. Check your connection and try again.",
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.ensureVisible(find.text('Sign out'));
      await tester.tap(find.text('Sign out'));

      verify(harness.cubit.start).called(1);
      verify(harness.cubit.signOut).called(1);
    });
  });
}
