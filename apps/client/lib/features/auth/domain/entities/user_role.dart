/// The role stored in `profiles.role`.
enum UserRole {
  student,
  teacher,
  assistant,
  parent;

  /// Maps a wire value to a role; unknown or missing values are [student],
  /// the least-privileged role.
  static UserRole fromWire(Object? value) => switch (value) {
    'teacher' => teacher,
    'assistant' => assistant,
    'parent' => parent,
    _ => student,
  };
}
