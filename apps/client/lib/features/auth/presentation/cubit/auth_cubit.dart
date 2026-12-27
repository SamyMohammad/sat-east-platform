import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/device_registration.dart';
import 'package:sat_east_client/features/auth/domain/entities/device_status.dart';
import 'package:sat_east_client/features/auth/domain/entities/sign_up_outcome.dart';
import 'package:sat_east_client/features/auth/domain/recovery_link.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/auth/domain/repositories/device_repository.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';

/// App-wide session state: sign-in, device registration and revocation checks.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit(
    this._auth,
    this._devices,
    this._reporter, {
    Stream<void> Function(Duration)? ticker,
    Uri? initialUri,
    this._checkEvery = const Duration(seconds: 60),
    this._now = DateTime.now,
  }) : _ticker = ticker ?? Stream<void>.periodic,
       _initialRecovery = RecoveryLink.parse(initialUri ?? Uri.base),
       super(const AuthUnknown());

  final AuthRepository _auth;
  final DeviceRepository _devices;
  final ErrorReporter _reporter;
  final Stream<void> Function(Duration) _ticker;
  final Duration _checkEvery;
  final RecoveryLinkResult _initialRecovery;
  final DateTime Function() _now;

  /// Wait between two confirmation emails (UX; GoTrue enforces its own).
  static const resendCooldown = Duration(seconds: 60);
  DateTime? _resentAt;
  String? _confirmReturnTo;

  StreamSubscription<void>? _tickSub;
  StreamSubscription<AppUser?>? _userSub;
  StreamSubscription<void>? _recoverySub;
  bool _startupHandled = false;
  bool _expiredRecovery = false;
  Future<void>? _pendingSignOut;
  bool _inFlight = false;

  /// True while [signOut] runs; new operations are rejected meanwhile.
  bool _signingOut = false;

  /// True while a session loss is being handled; duplicate events are dropped.
  bool _losingSession = false;

  /// Bumped by sign-out and close so in-flight work can detect it is stale.
  int _session = 0;

  /// Restores the session, registers the device, then routes by outcome.
  /// Also the retry from [AuthOffline].
  Future<void> start() async {
    if (isClosed) return;
    _recoverySub ??= _auth.passwordRecovery.listen(
      (_) => _onRecovery(),
      onError: _onRecoveryError,
    );
    // The SDK queues its replayed auth event when the listener subscribes.
    await Future<void>.value();
    if (isClosed) return;
    // Watch the session for the cubit's whole life: if it disappears while
    // signed in (token revoked, expired refresh), the user is signed out.
    _userSub ??= _auth.userChanges.listen(_onUserChanged);
    if (!_startupHandled) {
      _startupHandled = true;
      switch (_initialRecovery) {
        case RecoveryExpired():
          _expiredRecovery = true;
          _invalidateInFlight();
          emit(const AuthSignedOut(error: AppError(ErrorCodes.linkExpired)));
          return;
        case RecoveryRequested() || RecoveryNone():
          break;
      }
    }
    // A late retry must never interrupt a signed-in session or a form.
    if (state is! AuthUnknown && state is! AuthOffline) return;
    if (_expiredRecovery) return;
    if (_inFlight || _signingOut) return;
    final user = _auth.currentUser;
    if (user == null) {
      emit(const AuthSignedOut());
      return;
    }
    await _guarded((gen) async {
      emit(
        state is AuthOffline
            ? const AuthOffline(retrying: true)
            : const AuthBusy(),
      );
      try {
        await _registerCurrent(gen, retryOnTemporaryFailure: true);
      } finally {
        // A throw must not leave Retry disabled.
        if (!_stale(gen) && state == const AuthOffline(retrying: true)) {
          emit(const AuthOffline());
        }
      }
    });
  }

  Future<void> requestPasswordReset(String email, {String? captchaToken}) =>
      _guarded((gen) async {
        emit(const AuthBusy());
        final result = await _auth.requestPasswordReset(
          email,
          captchaToken: captchaToken,
        );
        if (_stale(gen)) return;
        switch (result) {
          case Success():
            _expiredRecovery = false;
            emit(AuthResetLinkSent(email));
          case Failure(:final error):
            _emitFormError(AuthForm.forgotPassword, error);
        }
      });

  Future<void> setNewPassword(String password) async {
    if (state is! AuthRecovery) return;
    await _guarded((gen) async {
      emit(const AuthRecovery(saving: true));
      final result = await _auth.updatePassword(password);
      if (_stale(gen)) return;
      switch (result) {
        case Success():
          await _registerCurrent(gen);
        case Failure(:final error):
          if (error.code == ErrorCodes.notAuthenticated ||
              error.code == ErrorCodes.linkExpired) {
            _expiredRecovery = true;
            emit(const AuthSignedOut(error: AppError(ErrorCodes.linkExpired)));
          } else {
            emit(AuthRecovery(error: error));
          }
      }
    });
  }

  void _onRecovery() {
    if (isClosed || _signingOut || _expiredRecovery || state is AuthRecovery) {
      return;
    }
    _invalidateInFlight();
    unawaited(_cancelTicker());
    emit(const AuthRecovery());
  }

  void _onRecoveryError(Object error) {
    if (isClosed || _signingOut) return;
    final failure = error is AppError
        ? error
        : const AppError(ErrorCodes.internal);
    if (failure.code == ErrorCodes.linkOtherDevice) {
      _onForeignRecoveryLink(failure);
      return;
    }
    if (state is! AuthRecovery &&
        !(state is AuthUnknown && failure.code == ErrorCodes.linkExpired)) {
      return;
    }
    _invalidateInFlight();
    if (failure.code == ErrorCodes.linkExpired ||
        failure.code == ErrorCodes.notAuthenticated) {
      _expiredRecovery = true;
      emit(const AuthSignedOut(error: AppError(ErrorCodes.linkExpired)));
    } else {
      emit(AuthRecovery(error: failure));
    }
  }

  /// Only a recovery link says so: other links (a sign-up confirmation
  /// opened in a browser) lack the verifier too and stay silent.
  void _onForeignRecoveryLink(AppError failure) {
    if (_initialRecovery is! RecoveryRequested || _auth.currentUser != null) {
      return;
    }
    if (state is! AuthUnknown && state is! AuthSignedOut) return;
    _invalidateInFlight();
    _expiredRecovery = true;
    emit(AuthSignedOut(error: failure));
  }

  Future<void> signIn(String email, String password, {String? captchaToken}) =>
      _guarded((gen) async {
        emit(const AuthBusy());
        final result = await _auth.signIn(
          email: email,
          password: password,
          captchaToken: captchaToken,
        );
        if (_stale(gen)) return;
        switch (result) {
          case Success(:final value):
            await _register(value, gen, form: AuthForm.signIn);
          case Failure(:final error):
            _emitFormError(AuthForm.signIn, error);
        }
      });

  Future<void> signUp(
    String email,
    String password,
    String fullName, {
    String? captchaToken,
    String? returnTo,
  }) => _guarded((gen) async {
    emit(const AuthBusy());
    final result = await _auth.signUp(
      email: email,
      password: password,
      fullName: fullName,
      captchaToken: captchaToken,
      returnTo: returnTo,
    );
    if (_stale(gen)) return;
    switch (result) {
      case Success(value: SignUpOutcome.confirmationSent):
        _confirmReturnTo = returnTo;
        // Sign-up just sent one. A second request now would be refused and
        // would still replace the first link's PKCE verifier.
        _resentAt = _now();
        emit(AuthConfirmationSent(email));
      case Success(value: SignUpOutcome.signedIn):
        await _registerCurrent(gen, form: AuthForm.signUp);
      case Failure(:final error):
        _emitFormError(AuthForm.signUp, error);
    }
  });

  Future<void> removeDevice(String deviceId) async {
    final gate = state;
    if (gate is! AuthDeviceGate) return;
    await _guarded((gen) async {
      emit(
        AuthDeviceGate(
          devices: gate.devices,
          changesLeft: gate.changesLeft,
          removing: true,
        ),
      );
      final result = await _devices.remove(deviceId);
      if (_stale(gen)) return;
      switch (result) {
        case Success():
          await _registerCurrent(gen);
        case Failure(:final error):
          emit(
            AuthDeviceGate(
              devices: gate.devices,
              changesLeft: error.code == ErrorCodes.deviceLimit
                  ? 0
                  : gate.changesLeft,
              error: error,
            ),
          );
      }
    });
  }

  /// Revocation check (timer tick or app resume). Only when signed in.
  Future<void> checkDevice() async {
    final current = state;
    if (current is AuthOffline) return start();
    if (current is! AuthSignedIn) return;
    await _guarded((gen) async {
      final result = await _devices.status();
      if (_stale(gen)) return;
      // A transient failure must never sign the user out, except a lost
      // session (not_authenticated), which is not transient.
      if (result is Failure<DeviceStatus>) {
        if (result.error.code == ErrorCodes.notAuthenticated) await signOut();
        return;
      }
      if (result is! Success<DeviceStatus>) return;
      switch (result.value) {
        case DeviceStatus.active:
          return;
        case DeviceStatus.revoked:
          await signOut(SignOutReason.deviceRemoved);
        case DeviceStatus.unknown:
          // Same rule: if re-registering fails (e.g. network), stay signed in.
          await _register(current.user, gen, keepStateOnFailure: true);
      }
    });
  }

  /// Drops a stale error (keeps the sign-out reason). SignedOut only.
  void clearError() {
    final current = state;
    if (current is AuthSignedOut && current.error != null) {
      _expiredRecovery = false;
      emit(AuthSignedOut(reason: current.reason, email: current.email));
    }
  }

  /// Drops an error that came from a form, as an auth form appears: its
  /// fields start blank. Start-up and link errors stay.
  void clearFormError() {
    final current = state;
    if (current is AuthSignedOut && current.form != null) clearError();
  }

  void _emitFormError(AuthForm form, AppError error) =>
      emit(AuthSignedOut(error: error, form: form));

  /// Time left before another confirmation email may be asked for.
  Duration get resendWait {
    final sent = _resentAt;
    if (sent == null) return Duration.zero;
    final left = resendCooldown - _now().difference(sent);
    return left.isNegative ? Duration.zero : left;
  }

  /// Sends the sign-up confirmation again. Returns null when sent. It never
  /// changes the state, so the screen asking for it stays put.
  Future<AppError?> resendConfirmation(
    String email, {
    String? captchaToken,
    String? returnTo,
  }) async {
    if (isClosed) return null;
    if (resendWait > Duration.zero) {
      return const AppError(ErrorCodes.rateLimited);
    }
    _resentAt = _now();
    final result = await _auth.resendConfirmation(
      email,
      captchaToken: captchaToken,
      returnTo: returnTo ?? _confirmReturnTo,
    );
    if (result case Failure(:final error)) {
      if (error.code != ErrorCodes.rateLimited) _resentAt = null;
      return error;
    }
    return null;
  }

  /// Leaves the check-inbox screen: back to the signed-out state.
  void acknowledgeConfirmation() {
    final email = switch (state) {
      AuthConfirmationSent(:final email) => email,
      AuthResetLinkSent(:final email) => email,
      _ => null,
    };
    if (email != null) emit(AuthSignedOut(email: email));
  }

  /// Overlapping calls share one sign-out; the first reason wins.
  Future<void> signOut([SignOutReason? reason]) => _pendingSignOut ??= _signOut(
    reason,
  ).whenComplete(() => _pendingSignOut = null);

  Future<void> _signOut(SignOutReason? reason) async {
    _signingOut = true;
    _invalidateInFlight();
    // The retry screen shows it is busy while the sign-out runs.
    if (!isClosed && state is AuthOffline) {
      emit(const AuthOffline(retrying: true));
    }
    try {
      await _cancelTicker();
      // Repository error ignored: the UI signs out regardless.
      await _auth.signOut();
      // Not an emit, so it runs even if the cubit was closed meanwhile.
      await _reporter.clearUser();
      if (isClosed) return;
      emit(AuthSignedOut(reason: reason));
    } finally {
      _signingOut = false;
    }
  }

  void _onUserChanged(AppUser? user) {
    // Our own sign-out also emits null; it handles its own state.
    if (user != null || _signingOut || _losingSession) return;
    final current = state;
    if (current is AuthSignedIn ||
        current is AuthDeviceGate ||
        current is AuthRecovery ||
        current is AuthConfirmationSent ||
        current is AuthOffline) {
      unawaited(_sessionLost(_session));
    }
  }

  Future<void> _sessionLost(int gen) async {
    // Defensive: only guards against close. Duplicate events are dropped by
    // [_losingSession] in [_onUserChanged], not by this check.
    if (_stale(gen)) return;
    final recovering = state is AuthRecovery;
    _losingSession = true;
    _invalidateInFlight();
    final mine = _session;
    Object? failure;
    StackTrace? failureTrace;
    try {
      await _cancelTicker();
      await _reporter.clearUser();
    } on Object catch (e, st) {
      // Cleanup failed, but the session is gone: the user must still be
      // signed out. Report after emitting.
      failure = e;
      failureTrace = st;
    }
    // Separate step so a failed cleanup above never leaves cached notes.
    try {
      await _auth.clearDeviceData();
    } on Object catch (e, st) {
      failure ??= e;
      failureTrace ??= st;
    }
    try {
      if (!_stale(mine)) {
        _expiredRecovery = recovering;
        emit(
          AuthSignedOut(
            error: recovering ? const AppError(ErrorCodes.linkExpired) : null,
          ),
        );
      }
    } finally {
      _losingSession = false;
    }
    if (failure != null) {
      await _reporter.captureError(
        failure,
        failureTrace,
        hint: 'AuthCubit session loss cleanup',
      );
    }
  }

  @override
  void onChange(Change<AuthState> change) {
    super.onChange(change);
    // The confirmation flow is over: its checkout must not follow another.
    if (change.nextState case AuthSignedIn() || AuthSignedOut()) {
      _confirmReturnTo = null;
    }
  }

  @override
  Future<void> close() async {
    _invalidateInFlight();
    await _userSub?.cancel();
    _userSub = null;
    await _recoverySub?.cancel();
    _recoverySub = null;
    await _cancelTicker();
    return super.close();
  }

  /// Makes every running operation stale and frees the in-flight guard.
  void _invalidateInFlight() {
    _session++;
    _inFlight = false;
  }

  bool _stale(int gen) => isClosed || gen != _session;

  Future<void> _guarded(Future<void> Function(int gen) body) async {
    if (isClosed || _inFlight || _signingOut || _losingSession) return;
    _inFlight = true;
    final gen = _session;
    try {
      await body(gen);
    } finally {
      // After a sign-out the guard belongs to a newer operation.
      if (gen == _session) _inFlight = false;
    }
  }

  /// Registers the device for the user of the stored session, once its role
  /// has been read.
  Future<void> _registerCurrent(
    int gen, {
    bool retryOnTemporaryFailure = false,
    AuthForm? form,
  }) async {
    final user = await _auth.getCurrentUser();
    if (_stale(gen)) return;
    switch (user) {
      case Success(:final value):
        await _register(
          value,
          gen,
          retryOnTemporaryFailure: retryOnTemporaryFailure,
          form: form,
        );
      case Failure(:final error):
        await _registerFailed(
          error,
          gen,
          retryOnTemporaryFailure: retryOnTemporaryFailure,
          form: form,
        );
    }
  }

  Future<void> _register(
    AppUser? user,
    int gen, {
    bool keepStateOnFailure = false,
    bool retryOnTemporaryFailure = false,
    AuthForm? form,
  }) async {
    if (_stale(gen)) return;
    if (user == null) {
      await _cancelTicker();
      if (_stale(gen)) return;
      emit(const AuthSignedOut(error: AppError(ErrorCodes.notAuthenticated)));
      return;
    }
    final result = await _devices.register();
    if (_stale(gen)) return;
    switch (result) {
      case Success(value: DeviceAllowed()):
        await _reporter.setUser(user.id);
        if (_stale(gen)) return;
        emit(AuthSignedIn(user));
        _startTicker();
      case Success(
        value: DeviceLimitReached(:final devices, :final changesLeft),
      ):
        await _cancelTicker();
        if (_stale(gen)) return;
        emit(AuthDeviceGate(devices: devices, changesLeft: changesLeft));
      case Failure(:final error):
        if (keepStateOnFailure) return;
        await _registerFailed(
          error,
          gen,
          retryOnTemporaryFailure: retryOnTemporaryFailure,
          form: form,
        );
    }
  }

  Future<void> _registerFailed(
    AppError error,
    int gen, {
    required bool retryOnTemporaryFailure,
    AuthForm? form,
  }) async {
    await _cancelTicker();
    if (_stale(gen)) return;
    // No connection, or the server failed: the session is kept.
    if (retryOnTemporaryFailure &&
        (error.code == ErrorCodes.network ||
            error.code == ErrorCodes.internal)) {
      emit(const AuthOffline());
    } else if (form != null) {
      _emitFormError(form, error);
    } else {
      emit(AuthSignedOut(error: error));
    }
  }

  void _startTicker() {
    unawaited(_tickSub?.cancel());
    _tickSub = _ticker(_checkEvery).listen((_) => unawaited(checkDevice()));
  }

  Future<void> _cancelTicker() async {
    final sub = _tickSub;
    _tickSub = null;
    await sub?.cancel();
  }
}
