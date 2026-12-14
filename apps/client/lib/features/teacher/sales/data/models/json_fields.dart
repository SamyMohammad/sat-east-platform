/// Field readers shared by the Sales models. Each throws [FormatException]
/// naming the key when the payload is malformed.
library;

/// A non-negative integer.
int jsonInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int || value < 0) throw FormatException(key);
  return value;
}

/// A non-negative integer, or null.
int? jsonOptInt(Map<String, Object?> json, String key) {
  if (json[key] == null) return null;
  return jsonInt(json, key);
}

/// A non-empty string.
String jsonString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) throw FormatException(key);
  return value;
}

/// A string, or null.
String? jsonOptString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) throw FormatException(key);
  return value;
}

/// An ISO 8601 date-time, or null.
DateTime? jsonOptDate(Map<String, Object?> json, String key) {
  final value = jsonOptString(json, key);
  return value == null ? null : DateTime.parse(value);
}

/// A boolean.
bool jsonBool(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException(key);
  return value;
}
