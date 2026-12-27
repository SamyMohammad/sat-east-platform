import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/router/return_path.dart';
import 'package:sat_east_client/features/auth/data/models/my_enrollment_model.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_enrollment.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_profile.dart';
import 'package:sat_east_client/features/auth/domain/entities/sign_up_outcome.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// GoTrue and own-account reads. Maps boundary exceptions to an [AppError].
class AuthRemoteDataSource {
  AuthRemoteDataSource(
    this._auth, {
    required this._client,
    bool isWeb = kIsWeb,
    Uri? baseUri,
    this._now = DateTime.now,
  }) : _origin = isWeb ? (baseUri ?? Uri.base).origin : null;

  final GoTrueClient _auth;
  final SupabaseClient _client;
  final String? _origin;
  final DateTime Function() _now;

  AppUser? get currentUser => _toUser(_auth.currentUser);

  /// Resolves role before restoring an authenticated session. Success(null)
  /// when signed out.
  Future<Result<AppUser?>> getCurrentUser() async {
    final user = _auth.currentUser;
    if (user == null) return const Success(null);
    return _withRole(user);
  }

  /// [user] with the role from its profile row. A role that could not be read
  /// is a failure, never a student.
  Future<Result<AppUser>> _withRole(User user) async {
    try {
      final profile = await _client
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();
      if (profile == null) {
        return const Failure(AppError(ErrorCodes.internal, 'no profile row'));
      }
      return Success(
        AppUser(
          id: user.id,
          email: user.email ?? '',
          role: UserRole.fromWire(profile['role']),
        ),
      );
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on AuthException catch (e) {
      return Failure(mapAuthException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Stream<AppUser?> get userChanges => _auth.onAuthStateChange
      .map((state) => _toUser(state.session?.user))
      .handleError((Object _) {})
      .distinct();

  Stream<void> get passwordRecovery => _auth.onAuthStateChange.transform(
    StreamTransformer<AuthState, void>.fromHandlers(
      handleData: (state, sink) {
        if (state.event == AuthChangeEvent.passwordRecovery) sink.add(null);
      },
      handleError: (error, stack, sink) {
        final mapped = switch (error) {
          AuthPKCEGrantCodeExchangeError() => const AppError(
            ErrorCodes.linkExpired,
          ),
          // gotrue gives this one no code.
          AuthException(:final message)
              when message.startsWith('Code verifier could not be found') =>
            const AppError(ErrorCodes.linkOtherDevice),
          AuthException(
            code: 'otp_expired' ||
                'access_denied' ||
                'flow_state_expired' ||
                'flow_state_not_found',
          ) =>
            const AppError(ErrorCodes.linkExpired),
          AuthException() => mapAuthException(error),
          _ => mapUnknownError(error),
        };
        sink.addError(mapped, stack);
      },
    ),
  );

  Future<Result<void>> requestPasswordReset(
    String email, {
    String? captchaToken,
  }) async {
    try {
      await _auth.resetPasswordForEmail(
        email,
        redirectTo: _origin == null ? null : '$_origin/?flow=recovery',
        captchaToken: captchaToken,
      );
      return const Success(null);
    } on AuthException catch (e) {
      if (e.code == 'user_not_found') return const Success(null);
      return Failure(mapAuthException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  /// Sends the sign-up confirmation again. The answer never says whether the
  /// email has an account.
  Future<Result<void>> resendConfirmation(
    String email, {
    String? captchaToken,
    String? returnTo,
  }) async {
    try {
      await _auth.resend(
        type: OtpType.signup,
        email: email,
        captchaToken: captchaToken,
        emailRedirectTo: _confirmRedirectTo(returnTo),
      );
      return const Success(null);
    } on AuthException catch (e) {
      // Both only happen for one address, so they would reveal it.
      if (e.code == 'user_not_found' ||
          e.code == 'over_email_send_rate_limit') {
        return const Success(null);
      }
      return Failure(mapAuthException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<void>> updatePassword(String password) async {
    try {
      await _auth.updateUser(UserAttributes(password: password));
      return const Success(null);
    } on AuthException catch (e) {
      return Failure(mapAuthException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<MyProfile>> getMyProfile() async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        return const Failure(AppError(ErrorCodes.notAuthenticated));
      }
      final email = user.email;
      if (email == null || email.isEmpty) {
        return const Failure(AppError(ErrorCodes.internal));
      }
      final profile = await _client
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .single();
      final fullName = profile['full_name'];
      if (fullName is! String) {
        return const Failure(AppError(ErrorCodes.internal));
      }
      return Success(MyProfile(fullName: fullName, email: email));
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on AuthException catch (e) {
      return Failure(mapAuthException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<List<MyEnrollment>>> listMyEnrollments() async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        return const Failure(AppError(ErrorCodes.notAuthenticated));
      }
      final rows = await _client
          .from('enrollments')
          .select(
            'course_id, target_test_date, expires_at, status, '
            'courses(title,code)',
          )
          .eq('user_id', user.id)
          .order('expires_at', ascending: false);
      final now = _now();
      final enrollments = <MyEnrollment>[];
      for (final row in rows) {
        final enrollment = myEnrollmentFromJson(row, now);
        if (enrollment != null) enrollments.add(enrollment);
      }
      return Success(List.unmodifiable(enrollments));
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on AuthException catch (e) {
      return Failure(mapAuthException(e));
    } on FormatException {
      return const Failure(AppError(ErrorCodes.internal));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<AppUser>> signIn({
    required String email,
    required String password,
    String? captchaToken,
  }) async {
    try {
      final response = await _auth.signInWithPassword(
        email: email,
        password: password,
        captchaToken: captchaToken,
      );
      final user = response.user ?? response.session?.user;
      if (user == null) return const Failure(AppError(ErrorCodes.internal));
      return await _withRole(user);
    } on AuthException catch (e) {
      return Failure(mapAuthException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<SignUpOutcome>> signUp({
    required String email,
    required String password,
    required String fullName,
    String? captchaToken,
    String? returnTo,
  }) async {
    try {
      final response = await _auth.signUp(
        email: email,
        password: password,
        data: {'full_name': fullName},
        captchaToken: captchaToken,
        emailRedirectTo: _confirmRedirectTo(returnTo),
      );
      // Supabase enumeration protection: an existing email comes back as a
      // user with no identities and no session.
      final identities = response.user?.identities;
      if (response.session == null &&
          identities != null &&
          identities.isEmpty) {
        return const Failure(AppError(ErrorCodes.emailTaken));
      }
      return Success(
        response.session == null
            ? SignUpOutcome.confirmationSent
            : SignUpOutcome.signedIn,
      );
    } on AuthException catch (e) {
      return Failure(mapAuthException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<void>> signOut() async {
    try {
      // The local session is gone before the server is told: a server that
      // never answers must not hold the screen.
      await _auth.signOut().timeout(const Duration(seconds: 5));
      return const Success(null);
    } on AuthException catch (e) {
      return Failure(mapAuthException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  /// The confirmation link target (PAY-02): the app root carrying `?next=`
  /// so the student lands back on checkout. Null on non-web or when
  /// [returnTo] is not a valid checkout path (the project default applies).
  String? _confirmRedirectTo(String? returnTo) {
    final origin = _origin;
    final next = safeReturnPath(returnTo);
    if (origin == null || next == null) return null;
    return '$origin/${Uri(queryParameters: {'next': next})}';
  }

  static AppUser? _toUser(User? user) =>
      user == null ? null : AppUser(id: user.id, email: user.email ?? '');
}
