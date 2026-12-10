import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/auth/domain/entities/user_role.dart';

final class AppUser extends Equatable {
  const AppUser({
    required this.id,
    required this.email,
    this.role = UserRole.student,
  });

  final String id;
  final String email;
  final UserRole role;

  bool get isTeacher => role == UserRole.teacher;
  bool get isAssistant => role == UserRole.assistant;

  /// Teachers and assistants may review manual payment requests.
  bool get canReviewPayments => isTeacher || isAssistant;

  /// Teacher or assistant: the roles that use the website-only staff area.
  bool get isStaff => isTeacher || isAssistant;

  // Keep the email out of toString (A.6).
  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [id, email, role];
}
