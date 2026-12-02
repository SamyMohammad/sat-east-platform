import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event_repository.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';

typedef TimerFactory = Timer Function(Duration, void Function());

/// Turns capture protection on while a student is signed in, off otherwise
/// (teachers, signed-out screens), and logs capture attempts (SEC-03/05/06).
///
/// Registered as a lazy singleton, like `AuthCubit`: it mirrors app-wide
/// session state and every protected screen reads the same instance.
class SecureScreenCubit extends Cubit<SecureScreenState> {
  SecureScreenCubit({
    required this._screen,
    required this._events,
    required this._auth,
    required this._authChanges,
    required this._currentAuth,
    required this._reporter,
    String Function()? currentRoute,
    this._startTimer = Timer.new,
    this.flashDuration = const Duration(seconds: 2),
  }) : _currentRoute = currentRoute ?? (() => ''),
       super(const SecureScreenState());

  /// How long content stays hidden after a PrintScreen press.
  final Duration flashDuration;

  final SecureScreen _screen;
  final CaptureEventRepository _events;
  final AuthRepository _auth;
  final Stream<AuthState> _authChanges;
  final AuthState Function() _currentAuth;
  final ErrorReporter _reporter;
  final TimerFactory _startTimer;
  String Function() _currentRoute;

  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<bool>? _obscuredSub;
  StreamSubscription<CaptureEvent>? _eventsSub;
  Timer? _flashTimer;
  Future<void> _platform = Future<void>.value();
  String? _userId;
  bool _deviceObscured = false;
  bool _flashing = false;

  /// Lets the app tell the cubit which route the user is on (path only).
  // ignore: use_setters_to_change_properties
  void bindRoute(String Function() currentRoute) =>
      _currentRoute = currentRoute;

  /// Applies the current session and follows later changes.
  void start() {
    if (isClosed || _authSub != null) return;
    _obscuredSub = _screen.obscured.listen(_onDeviceObscured);
    _eventsSub = _screen.captureEvents.listen(_onCapture);
    _authSub = _authChanges.listen(_apply);
    _apply(_currentAuth());
  }

  void _apply(AuthState auth) {
    if (isClosed) return;
    switch (auth) {
      case AuthSignedIn(:final user) when !user.isTeacher:
        unawaited(_enable(user));
      case AuthBusy():
        break;
      case _:
        _disable();
    }
  }

  Future<void> _enable(AppUser user) async {
    if (_userId == user.id) return;
    _userId = user.id;
    final shortId = _shortId(user.id);
    emit(SecureScreenState(enabled: true, watermark: shortId));
    _queue(_screen.enable, 'enable');
    final profile = await _auth.getMyProfile();
    if (isClosed || _userId != user.id) return;
    switch (profile) {
      case Success(:final value):
        final name = value.fullName.trim();
        if (name.isNotEmpty) {
          emit(
            SecureScreenState(
              enabled: true,
              obscured: state.obscured,
              watermark: '$name · $shortId',
            ),
          );
        }
      case Failure(:final error):
        // The short id alone still traces the account.
        unawaited(_reporter.captureError(error, null, hint: 'watermark name'));
    }
  }

  void _disable() {
    if (_userId == null) return;
    _userId = null;
    _deviceObscured = false;
    _flashing = false;
    _flashTimer?.cancel();
    _flashTimer = null;
    emit(const SecureScreenState());
    _queue(_screen.disable, 'disable');
  }

  /// Platform calls run in order, so a quick sign-out cannot overtake enable.
  void _queue(Future<void> Function() op, String hint) {
    _platform = _platform.then((_) async {
      try {
        await op();
      } on Object catch (e, stack) {
        await _reporter.captureError(e, stack, hint: 'secure screen $hint');
      }
    });
  }

  void _onDeviceObscured(bool obscured) {
    if (isClosed || _userId == null) return;
    _deviceObscured = obscured;
    _emitObscured();
  }

  void _onCapture(CaptureEvent event) {
    if (isClosed || _userId == null) return;
    if (event.kind == CaptureKind.printscreen) _flash();
    unawaited(_log(event));
  }

  void _flash() {
    _flashTimer?.cancel();
    _flashing = true;
    _emitObscured();
    _flashTimer = _startTimer(flashDuration, () {
      _flashing = false;
      if (!isClosed) _emitObscured();
    });
  }

  void _emitObscured() {
    final value = _deviceObscured || _flashing;
    if (value == state.obscured || !state.enabled) return;
    emit(
      SecureScreenState(
        enabled: true,
        obscured: value,
        watermark: state.watermark,
      ),
    );
  }

  Future<void> _log(CaptureEvent event) async {
    final result = await _events.log(event, route: _currentRoute());
    // rate_limited is the server throttle working as designed;
    // not_authenticated is a sign-out racing the capture event.
    if (result case Failure(:final error)
        when error.code != ErrorCodes.rateLimited &&
            error.code != ErrorCodes.notAuthenticated) {
      unawaited(_reporter.captureError(error, null, hint: 'log capture event'));
    }
  }

  /// Upper-cased first 6 hex digits of the user id, as the video watermark.
  static String _shortId(String id) {
    final hex = id.replaceAll('-', '');
    return (hex.length > 6 ? hex.substring(0, 6) : hex).toUpperCase();
  }

  @override
  Future<void> close() async {
    _flashTimer?.cancel();
    await _authSub?.cancel();
    await _obscuredSub?.cancel();
    await _eventsSub?.cancel();
    if (_userId != null) {
      _userId = null;
      _queue(_screen.disable, 'disable');
    }
    await _platform;
    return super.close();
  }
}
