import 'package:sat_east_client/core/errors/result.dart';

import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_enrollment.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_profile.dart';
import 'package:sat_east_client/features/auth/domain/entities/sign_up_outcome.dart';

abstract interface class AuthRepository {
  AppUser? get currentUser;
  Future<Result<AppUser?>> getCurrentUser();
  Stream<AppUser?> get userChanges;
  Stream<void> get passwordRecovery;
  Future<Result<void>> requestPasswordReset(
    String email, {
    String? captchaToken,
  });
  Future<Result<void>> resendConfirmation(
    String email, {
    String? captchaToken,
    String? returnTo,
  });
  Future<Result<void>> updatePassword(String password);
  Future<Result<MyProfile>> getMyProfile();
  Future<Result<List<MyEnrollment>>> listMyEnrollments();
  Future<Result<AppUser>> signIn({
    required String email,
    required String password,
    String? captchaToken,
  });
  Future<Result<SignUpOutcome>> signUp({
    required String email,
    required String password,
    required String fullName,
    String? captchaToken,
    String? returnTo,
  });

  /// Signs out and clears device data ([clearDeviceData]).
  Future<Result<void>> signOut();

  /// Clears data kept on this device for the signed-in user (the notes
  /// cache). [signOut] already does this; call it when the session ends
  /// without a sign-out (session loss).
  Future<void> clearDeviceData();
}
