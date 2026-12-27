import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:sat_east_client/features/auth/domain/entities/app_user.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_enrollment.dart';
import 'package:sat_east_client/features/auth/domain/entities/my_profile.dart';
import 'package:sat_east_client/features/auth/domain/entities/sign_up_outcome.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  /// `clearDeviceData` clears data kept on the device for the signed-in user
  /// (the notes cache). It runs on sign-out whatever the result, and on session
  /// loss; it must not throw.
  AuthRepositoryImpl(this._remote, {this._clearDeviceData});

  final AuthRemoteDataSource _remote;
  final Future<void> Function()? _clearDeviceData;

  @override
  AppUser? get currentUser => _remote.currentUser;

  @override
  Future<Result<AppUser?>> getCurrentUser() => _remote.getCurrentUser();

  @override
  Stream<AppUser?> get userChanges => _remote.userChanges;

  @override
  Stream<void> get passwordRecovery => _remote.passwordRecovery;

  @override
  Future<Result<void>> requestPasswordReset(
    String email, {
    String? captchaToken,
  }) => _remote.requestPasswordReset(email, captchaToken: captchaToken);

  @override
  Future<Result<void>> resendConfirmation(
    String email, {
    String? captchaToken,
    String? returnTo,
  }) => _remote.resendConfirmation(
    email,
    captchaToken: captchaToken,
    returnTo: returnTo,
  );

  @override
  Future<Result<void>> updatePassword(String password) =>
      _remote.updatePassword(password);

  @override
  Future<Result<MyProfile>> getMyProfile() => _remote.getMyProfile();

  @override
  Future<Result<List<MyEnrollment>>> listMyEnrollments() =>
      _remote.listMyEnrollments();

  @override
  Future<Result<AppUser>> signIn({
    required String email,
    required String password,
    String? captchaToken,
  }) => _remote.signIn(
    email: email,
    password: password,
    captchaToken: captchaToken,
  );

  @override
  Future<Result<SignUpOutcome>> signUp({
    required String email,
    required String password,
    required String fullName,
    String? captchaToken,
    String? returnTo,
  }) => _remote.signUp(
    email: email,
    password: password,
    fullName: fullName,
    captchaToken: captchaToken,
    returnTo: returnTo,
  );

  @override
  Future<Result<void>> signOut() async {
    final result = await _remote.signOut();
    await clearDeviceData();
    return result;
  }

  @override
  Future<void> clearDeviceData() async => _clearDeviceData?.call();
}
