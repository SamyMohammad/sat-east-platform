import 'package:equatable/equatable.dart';

final class AppUser extends Equatable {
  const AppUser({
    required this.id,
    required this.email,
    this.isTeacher = false,
    bool isStaff = false,
  }) : isStaff = isStaff || isTeacher;

  final String id;
  final String email;
  final bool isTeacher;

  /// Teacher or assistant: the roles that use the website-only staff area.
  final bool isStaff;

  // Keep the email out of toString (A.6).
  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [id, email, isTeacher, isStaff];
}
