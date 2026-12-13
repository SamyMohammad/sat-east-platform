import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';

/// Parses `teacher_list_assistants`. Throws [FormatException] on bad input.
List<Assistant> assistantsFromJson(Object? raw) {
  if (raw is! List) throw const FormatException('assistants');
  return [
    for (final row in raw)
      row is Map
          ? _assistant(row.cast<String, Object?>())
          : throw const FormatException('assistant row'),
  ];
}

Assistant _assistant(Map<String, Object?> json) {
  final name = json['name'];
  final since = json['since'];
  if (name != null && name is! String) throw const FormatException('name');
  if (since != null && since is! String) throw const FormatException('since');
  return Assistant(
    userId: _string(json, 'user_id'),
    name: ((name as String?) ?? '').trim(),
    email: _string(json, 'email'),
    since: since == null ? null : DateTime.parse(since as String),
  );
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  throw FormatException(key);
}
