import 'package:sat_east_client/features/teacher/questions/domain/entities/regrade.dart';

RegradePreview regradePreviewFromJson(Object? json) {
  final map = _map(json);
  return RegradePreview(
    version: _count(map, 'version', min: 1),
    students: _count(map, 'students'),
    attempts: _count(map, 'attempts'),
    newPasses: _count(map, 'new_passes'),
  );
}

RegradeResult regradeResultFromJson(Object? json) {
  final map = _map(json);
  return RegradeResult(
    students: _count(map, 'students'),
    attempts: _count(map, 'attempts'),
    newPasses: _count(map, 'new_passes'),
  );
}

Map<String, Object?> _map(Object? json) => json is Map<String, Object?>
    ? json
    : throw const FormatException('regrade');

int _count(Map<String, Object?> json, String field, {int min = 0}) {
  final value = json[field];
  return value is int && value >= min ? value : throw FormatException(field);
}
