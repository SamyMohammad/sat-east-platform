import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event_repository.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_profile.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';

class _MockAuth extends Mock implements AuthRepository {}

class _MockEvents extends Mock implements CaptureEventRepository {}

class _MockReporter extends Mock implements ErrorReporter {}

class _FakeScreen implements SecureScreen {
  final calls = <String>[];
  Object? enableError;

  /// When true each enable waits for the test to finish it through [gates].
  bool gated = false;
  final gates = <Completer<void>>[];
  int _running = 0;
  int maxRunning = 0;
  final events = StreamController<CaptureEvent>.broadcast(sync: true);
  final obscuredController = StreamController<bool>.broadcast(sync: true);

  @override
  bool requiresConfirmation = false;

  @override
  CapturePlatform get platform => CapturePlatform.web;

  @override
  Future<void> enable() async {
    calls.add('enable');
    _running++;
    if (_running > maxRunning) maxRunning = _running;
    try {
      if (gated) {
        final gate = Completer<void>();
        gates.add(gate);
        await gate.future;
      }
      // Tests inject arbitrary exception types.
      // ignore: only_throw_errors
      if (enableError != null) throw enableError!;
    } finally {
      _running--;
    }
  }

  @override
  Future<void> disable() async => calls.add('disable');

  @override
  Stream<CaptureEvent> get captureEvents => events.stream;

  @override
  Stream<bool> get obscured => obscuredController.stream;
}

const _student = AppUser(
  id: 'abcdef12-3456-7890-abcd-ef1234567890',
  email: 's@x.com',
);
const _other = AppUser(
  id: '11111111-2222-3333-4444-555555555555',
  email: 'o@x.com',
);
const _teacher = AppUser(
  id: 'teach-1',
  email: 't@x.com',
  role: UserRole.teacher,
);
const _profile = MyProfile(fullName: 'Sara Ali', email: 's@x.com');

void main() {
  late _FakeScreen screen;
  late _MockAuth auth;
  late _MockEvents events;
  late _MockReporter reporter;
  late StreamController<AuthState> authChanges;
  late AuthState current;
  late List<(Duration, void Function())> timers;
  late SecureScreenCubit cubit;

  setUpAll(() {
    registerFallbackValue(const CaptureEvent(CaptureKind.screenshot));
    registerFallbackValue(StackTrace.empty);
  });

  setUp(() {
    screen = _FakeScreen();
    auth = _MockAuth();
    events = _MockEvents();
    reporter = _MockReporter();
    authChanges = StreamController<AuthState>.broadcast();
    current = const AuthSignedOut();
    timers = [];
    when(
      () => auth.getMyProfile(),
    ).thenAnswer((_) async => const Success(_profile));
    when(
      () => events.log(any(), route: any(named: 'route')),
    ).thenAnswer((_) async => const Success(null));
    when(
      () => reporter.captureError(any(), any(), hint: any(named: 'hint')),
    ).thenAnswer((_) async {});
    cubit = SecureScreenCubit(
      screen: screen,
      events: events,
      auth: auth,
      authChanges: authChanges.stream,
      currentAuth: () => current,
      reporter: reporter,
      currentRoute: () => '/topics/t1',
      startTimer: (duration, callback) {
        timers.add((duration, callback));
        return Timer(const Duration(days: 1), () {});
      },
    );
  });

  tearDown(() async {
    // A test may leave an enable pending; close() waits for the platform.
    for (final gate in screen.gates) {
      if (!gate.isCompleted) gate.complete();
    }
    await cubit.close();
    await authChanges.close();
  });

  Future<void> settle() => pumpEventQueue();

  test('SEC-03: starts disabled', () {
    expect(cubit.state, const SecureScreenState());
  });

  test('SEC-03: a student already signed in is protected at start', () async {
    current = const AuthSignedIn(_student);

    cubit.start();
    await settle();

    expect(screen.calls, ['enable']);
    expect(cubit.state.enabled, isTrue);
  });

  test('SEC-03: a teacher is not protected', () async {
    current = const AuthSignedIn(_teacher);

    cubit.start();
    await settle();

    expect(screen.calls, isEmpty);
    expect(cubit.state.enabled, isFalse);
  });

  test('SEC-03: signed-out screens are not protected', () async {
    cubit.start();
    await settle();

    expect(screen.calls, isEmpty);
    expect(cubit.state, const SecureScreenState());
  });

  test('SEC-03: sign-in enables and sign-out disables', () async {
    cubit.start();
    authChanges.add(const AuthSignedIn(_student));
    await settle();
    authChanges.add(const AuthSignedOut());
    await settle();

    expect(screen.calls, ['enable', 'disable']);
    expect(cubit.state, const SecureScreenState());
  });

  test('SEC-03: a transient busy state does not toggle protection', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    authChanges.add(const AuthBusy());
    await settle();

    expect(screen.calls, ['enable']);
    expect(cubit.state.enabled, isTrue);
  });

  test('SEC-03: the same student twice enables once', () async {
    cubit.start();
    authChanges
      ..add(const AuthSignedIn(_student))
      ..add(const AuthSignedIn(_student));
    await settle();

    expect(screen.calls, ['enable']);
  });

  test('SEC-03: switching from student to teacher disables', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    authChanges.add(const AuthSignedIn(_teacher));
    await settle();

    expect(screen.calls, ['enable', 'disable']);
    expect(cubit.state.enabled, isFalse);
  });

  test('SEC-03: a quick sign-out keeps platform calls in order', () async {
    cubit.start();
    authChanges
      ..add(const AuthSignedIn(_student))
      ..add(const AuthSignedOut());
    await settle();

    expect(screen.calls, ['enable', 'disable']);
  });

  test('SEC-03: a platform failure is reported, not swallowed', () async {
    screen.enableError = StateError('no plugin');
    current = const AuthSignedIn(_student);

    cubit.start();
    await settle();

    verify(
      () => reporter.captureError(
        any(that: isStateError),
        any(),
        hint: 'secure screen enable',
      ),
    ).called(1);
    expect(cubit.state.enabled, isTrue);
  });

  test('SEC-05: watermark is name and short id from the profile', () async {
    current = const AuthSignedIn(_student);

    cubit.start();
    await settle();

    expect(cubit.state.watermark, 'Sara Ali · ABCDEF');
  });

  test('SEC-05: watermark falls back to the short id alone', () async {
    when(
      () => auth.getMyProfile(),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
    current = const AuthSignedIn(_student);

    cubit.start();
    await settle();

    expect(cubit.state.watermark, 'ABCDEF');
    verify(
      () => reporter.captureError(
        const AppError(ErrorCodes.network),
        any(),
        hint: 'watermark name',
      ),
    ).called(1);
  });

  test('SEC-05: a blank profile name keeps the short id only', () async {
    when(() => auth.getMyProfile()).thenAnswer(
      (_) async => const Success(MyProfile(fullName: '  ', email: 'a@b.c')),
    );
    current = const AuthSignedIn(_student);

    cubit.start();
    await settle();

    expect(cubit.state.watermark, 'ABCDEF');
  });

  test('SEC-05: a late profile after sign-out is ignored', () async {
    final profile = Completer<Result<MyProfile>>();
    when(() => auth.getMyProfile()).thenAnswer((_) => profile.future);
    cubit.start();
    authChanges.add(const AuthSignedIn(_student));
    await settle();
    authChanges.add(const AuthSignedOut());
    await settle();

    profile.complete(const Success(_profile));
    await settle();

    expect(cubit.state, const SecureScreenState());
  });

  test('SEC-05: device obscured state reaches the cubit state', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    screen.obscuredController.add(true);
    expect(cubit.state.obscured, isTrue);
    screen.obscuredController.add(false);
    expect(cubit.state.obscured, isFalse);
  });

  test('SEC-05: obscured is ignored while disabled', () async {
    cubit.start();
    await settle();

    screen.obscuredController.add(true);

    expect(cubit.state.obscured, isFalse);
  });

  test('SEC-05: sign-out reveals content', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();
    screen.obscuredController.add(true);

    authChanges.add(const AuthSignedOut());
    await settle();

    expect(cubit.state.obscured, isFalse);
  });

  test('SEC-06: a capture event is logged with the current route', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    screen.events.add(const CaptureEvent(CaptureKind.screenshot));
    await settle();

    verify(
      () => events.log(
        const CaptureEvent(CaptureKind.screenshot),
        route: '/topics/t1',
      ),
    ).called(1);
  });

  test('SEC-06: a screenshot does not obscure content', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    screen.events.add(const CaptureEvent(CaptureKind.screenshot));
    await settle();

    expect(cubit.state.obscured, isFalse);
    expect(timers, isEmpty);
  });

  test('SEC-05: PrintScreen flashes the blur then reveals', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    screen.events.add(const CaptureEvent(CaptureKind.printscreen));
    expect(cubit.state.obscured, isTrue);
    expect(timers.single.$1, cubit.flashDuration);
    timers.single.$2();

    expect(cubit.state.obscured, isFalse);
  });

  test('SEC-05: the flash does not end a focus-loss blur', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();
    screen.obscuredController.add(true);
    screen.events.add(const CaptureEvent(CaptureKind.printscreen));

    timers.single.$2();

    expect(cubit.state.obscured, isTrue);
  });

  test('SEC-06: events are ignored when no student is signed in', () async {
    current = const AuthSignedIn(_teacher);
    cubit.start();
    await settle();

    screen.events.add(const CaptureEvent(CaptureKind.screenshot));
    await settle();

    verifyNever(() => events.log(any(), route: any(named: 'route')));
  });

  test('SEC-06: a failed log is reported', () async {
    when(
      () => events.log(any(), route: any(named: 'route')),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    screen.events.add(const CaptureEvent(CaptureKind.recording));
    await settle();

    verify(
      () => reporter.captureError(
        const AppError(ErrorCodes.network),
        any(),
        hint: 'log capture event',
      ),
    ).called(1);
  });

  test('SEC-06: rate_limited is expected and not reported', () async {
    when(
      () => events.log(any(), route: any(named: 'route')),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.rateLimited)));
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    screen.events.add(const CaptureEvent(CaptureKind.recording));
    await settle();

    verifyNever(
      () => reporter.captureError(any(), any(), hint: any(named: 'hint')),
    );
  });

  test('SEC-06: not_authenticated (sign-out race) is not reported', () async {
    when(() => events.log(any(), route: any(named: 'route'))).thenAnswer(
      (_) async => const Failure(AppError(ErrorCodes.notAuthenticated)),
    );
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    screen.events.add(const CaptureEvent(CaptureKind.recording));
    await settle();

    verifyNever(
      () => reporter.captureError(any(), any(), hint: any(named: 'hint')),
    );
  });

  test('SEC-06: bindRoute changes the logged route', () async {
    current = const AuthSignedIn(_student);
    cubit
      ..bindRoute(() => '/quiz')
      ..start();
    await settle();

    screen.events.add(const CaptureEvent(CaptureKind.screenshot));
    await settle();

    verify(() => events.log(any(), route: '/quiz')).called(1);
  });

  test('SEC-03: close disables protection and stops listening', () async {
    current = const AuthSignedIn(_student);
    cubit.start();
    await settle();

    await cubit.close();
    screen.events.add(const CaptureEvent(CaptureKind.screenshot));
    await settle();

    expect(screen.calls, ['enable', 'disable']);
    verifyNever(() => events.log(any(), route: any(named: 'route')));
  });

  test('SEC-03: start twice subscribes once', () async {
    current = const AuthSignedIn(_student);
    cubit
      ..start()
      ..start();
    await settle();

    expect(screen.calls, ['enable']);
  });

  group('SEC-13: fail closed where the platform must confirm', () {
    setUp(() => screen.requiresConfirmation = true);

    ProtectionStatus status() => cubit.state.protection;

    test('content is pending until the first read-back', () async {
      screen.gated = true;
      current = const AuthSignedIn(_student);

      cubit.start();
      await settle();

      expect(status(), ProtectionStatus.pending);
      expect(cubit.state.contentBlocked, isTrue);

      screen.gates.single.complete();
      await settle();

      expect(status(), ProtectionStatus.confirmed);
      expect(cubit.state.contentBlocked, isFalse);
    });

    test(
      'an enable that throws leaves content blocked and is reported',
      () async {
        screen.enableError = StateError('affinity');
        current = const AuthSignedIn(_student);

        cubit.start();
        await settle();

        expect(status(), ProtectionStatus.failed);
        expect(cubit.state.contentBlocked, isTrue);
        verify(
          () => reporter.captureError(
            any(that: isStateError),
            any(),
            hint: 'secure screen enable',
          ),
        ).called(1);
      },
    );

    test('teachers and signed-out screens are never blocked', () async {
      current = const AuthSignedIn(_teacher);
      cubit.start();
      await settle();

      expect(cubit.state.contentBlocked, isFalse);
      expect(status(), ProtectionStatus.notRequired);

      authChanges.add(const AuthSignedOut());
      await settle();

      expect(cubit.state.contentBlocked, isFalse);
    });

    test('the profile name arriving keeps the protection status', () async {
      screen.gated = true;
      current = const AuthSignedIn(_student);

      cubit.start();
      await settle();

      expect(cubit.state.watermark, 'Sara Ali · ABCDEF');
      expect(status(), ProtectionStatus.pending);
    });

    test('retry after a failure confirms and unblocks', () async {
      screen.enableError = StateError('affinity');
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      screen.enableError = null;

      cubit.retry();
      expect(status(), ProtectionStatus.pending);
      await settle();

      expect(status(), ProtectionStatus.confirmed);
      expect(screen.calls, ['enable', 'enable']);
    });

    test('a retry that fails again is reported again', () async {
      screen.enableError = StateError('affinity');
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();

      cubit.retry();
      await settle();

      expect(status(), ProtectionStatus.failed);
      verify(
        () => reporter.captureError(any(), any(), hint: 'secure screen enable'),
      ).called(2);
    });

    test('SEC-13: failures count the first one and each retry', () async {
      screen.enableError = StateError('affinity');
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      expect(cubit.state.failures, 1);
      cubit.retry();
      await settle();
      expect(cubit.state.retriesKeepFailing, isFalse);

      cubit.retry();
      await settle();

      expect(cubit.state.retriesKeepFailing, isTrue);
    });

    test('SEC-13: a confirmed retry resets the failure count', () async {
      screen.enableError = StateError('affinity');
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      screen.enableError = null;

      cubit.retry();
      await settle();

      expect(cubit.state.failures, 0);
    });

    test('repeated retry taps make one platform call at a time', () async {
      screen.enableError = StateError('affinity');
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      screen
        ..enableError = null
        ..gated = true;

      cubit
        ..retry()
        ..retry()
        ..retry();
      await settle();
      screen.gates.single.complete();
      await settle();

      expect(screen.calls, ['enable', 'enable']);
      expect(screen.maxRunning, 1);
      expect(status(), ProtectionStatus.confirmed);
    });

    test('retry does nothing unless protection failed', () async {
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();

      cubit.retry();
      await settle();

      expect(screen.calls, ['enable']);
      expect(status(), ProtectionStatus.confirmed);
    });

    test('retry after sign-out does nothing', () async {
      screen.enableError = StateError('affinity');
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      authChanges.add(const AuthSignedOut());
      await settle();

      cubit.retry();
      await settle();

      expect(screen.calls, ['enable', 'disable']);
      expect(cubit.state, const SecureScreenState());
    });

    test('a late success after sign-out stays signed out', () async {
      screen.gated = true;
      cubit.start();
      authChanges.add(const AuthSignedIn(_student));
      await settle();
      authChanges.add(const AuthSignedOut());
      await settle();

      screen.gates.single.complete();
      await settle();

      expect(cubit.state, const SecureScreenState());
      expect(screen.calls, ['enable', 'disable']);
    });

    test(
      'a late failure after sign-out is reported but changes nothing',
      () async {
        screen.gated = true;
        cubit.start();
        authChanges.add(const AuthSignedIn(_student));
        await settle();
        authChanges.add(const AuthSignedOut());
        await settle();

        screen.gates.single.completeError(StateError('late'));
        await settle();

        expect(cubit.state, const SecureScreenState());
        verify(
          () =>
              reporter.captureError(any(), any(), hint: 'secure screen enable'),
        ).called(1);
      },
    );

    test('an old student result cannot unlock the new student', () async {
      screen.gated = true;
      cubit.start();
      authChanges.add(const AuthSignedIn(_student));
      await settle();
      authChanges.add(const AuthSignedIn(_other));
      await settle();

      screen.gates[0].complete();
      await settle();

      expect(status(), ProtectionStatus.pending);
      expect(cubit.state.contentBlocked, isTrue);

      screen.gates[1].complete();
      await settle();

      expect(status(), ProtectionStatus.confirmed);
    });

    test('an old student failure cannot lock the new student', () async {
      screen.gated = true;
      cubit.start();
      authChanges.add(const AuthSignedIn(_student));
      await settle();
      authChanges.add(const AuthSignedIn(_other));
      await settle();

      screen.gates[0].completeError(StateError('old'));
      await settle();
      screen.gates[1].complete();
      await settle();

      expect(status(), ProtectionStatus.confirmed);
    });

    test('close during a pending call does not emit afterwards', () async {
      screen.gated = true;
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();

      final closing = cubit.close();
      screen.gates.single.complete();
      await closing;

      expect(cubit.isClosed, isTrue);
    });

    test('recheck re-applies protection and stays visible meanwhile', () async {
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      screen.gated = true;

      cubit.recheck();
      await settle();

      expect(screen.calls, ['enable', 'enable']);
      expect(status(), ProtectionStatus.confirmed);
      expect(cubit.state.contentBlocked, isFalse);

      screen.gates.single.complete();
      await settle();

      expect(status(), ProtectionStatus.confirmed);
    });

    test('a failed recheck hides the content and is reported', () async {
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      screen.enableError = StateError('lost');

      cubit.recheck();
      await settle();

      expect(status(), ProtectionStatus.failed);
      verify(
        () => reporter.captureError(any(), any(), hint: 'secure screen enable'),
      ).called(1);
    });

    test(
      'a report that never finishes does not delay hiding or retry',
      () async {
        when(
          () => reporter.captureError(any(), any(), hint: any(named: 'hint')),
        ).thenAnswer((_) => Completer<void>().future);
        screen.enableError = StateError('affinity');
        current = const AuthSignedIn(_student);

        cubit.start();
        await settle();

        expect(status(), ProtectionStatus.failed);
        screen.enableError = null;
        cubit.retry();
        await settle();
        expect(status(), ProtectionStatus.confirmed);
      },
    );

    test('overlapping rechecks make one platform call', () async {
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      screen.gated = true;

      cubit
        ..recheck()
        ..recheck();
      await settle();
      screen.gates.single.complete();
      await settle();

      expect(screen.calls, ['enable', 'enable']);
    });

    test('recheck while failed behaves like retry', () async {
      screen.enableError = StateError('affinity');
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      screen.enableError = null;

      cubit.recheck();
      await settle();

      expect(status(), ProtectionStatus.confirmed);
    });

    test('recheck while pending or signed out does nothing', () async {
      screen.gated = true;
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();

      cubit.recheck();
      await settle();

      expect(screen.calls, ['enable']);

      authChanges.add(const AuthSignedOut());
      screen.gates.single.complete();
      await settle();
      cubit.recheck();
      await settle();

      expect(screen.calls, ['enable', 'disable']);
    });

    test('a recheck result after sign-out changes nothing', () async {
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();
      screen.gated = true;
      cubit.recheck();
      await settle();
      authChanges.add(const AuthSignedOut());
      await settle();

      screen.gates.single.completeError(StateError('late'));
      await settle();

      expect(cubit.state, const SecureScreenState());
    });
  });

  group('SEC-13: platforms that do not confirm are unchanged', () {
    test('a failing enable never blocks content', () async {
      screen.enableError = StateError('no plugin');
      current = const AuthSignedIn(_student);

      cubit.start();
      await settle();

      expect(cubit.state.protection, ProtectionStatus.notRequired);
      expect(cubit.state.contentBlocked, isFalse);
    });

    test('recheck and retry make no platform calls', () async {
      current = const AuthSignedIn(_student);
      cubit.start();
      await settle();

      cubit
        ..recheck()
        ..retry();
      await settle();

      expect(screen.calls, ['enable']);
    });
  });
}
