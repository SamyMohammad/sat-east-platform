import 'package:equatable/equatable.dart';

/// A teacher-appointed assistant (`teacher_list_assistants`).
class Assistant extends Equatable {
  const Assistant({
    required this.userId,
    required this.name,
    required this.email,
    this.since,
  });

  final String userId;

  /// Empty when the profile has no display name.
  final String name;
  final String email;
  final DateTime? since;

  String get label => name.isEmpty ? email : name;

  @override
  List<Object?> get props => [userId, name, email, since];
}

/// Basic shape check for the add form (UX only; the server looks the account
/// up and answers `student_not_found`).
bool looksLikeEmail(String text) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text.trim());
