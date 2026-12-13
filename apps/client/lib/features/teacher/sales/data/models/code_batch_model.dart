import 'package:sat_east_client/features/teacher/sales/data/models/json_fields.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';

/// Parses `teacher_list_code_batches`. Throws [FormatException] on bad input.
CodeBatchesPage codeBatchesPageFromJson(Object? raw) {
  final json = _map(raw, 'page');
  final rows = json['rows'];
  if (rows is! List) throw const FormatException('rows');
  return CodeBatchesPage(
    total: jsonInt(json, 'total'),
    page: jsonInt(json, 'page'),
    pageSize: jsonInt(json, 'page_size'),
    maxCount: jsonInt(json, 'max_count'),
    rows: [for (final row in rows) codeBatchFromJson(_map(row, 'row'))],
  );
}

/// Parses `teacher_get_code_batch`. Throws [FormatException] on bad input.
CodeBatchDetail codeBatchDetailFromJson(Object? raw) {
  final json = _map(raw, 'batch detail');
  final codes = json['codes'];
  if (codes is! List) throw const FormatException('codes');
  return CodeBatchDetail(
    batch: codeBatchFromJson(_map(json['batch'], 'batch')),
    codes: [for (final code in codes) _code(_map(code, 'code row'))],
  );
}

CodeBatch codeBatchFromJson(Map<String, Object?> json) {
  final note = jsonOptString(json, 'note')?.trim();
  return CodeBatch(
    batchId: jsonString(json, 'batch_id'),
    courseId: jsonString(json, 'course_id'),
    courseTitle: jsonOptString(json, 'course_title'),
    note: note == null || note.isEmpty ? null : note,
    createdAt: DateTime.parse(jsonString(json, 'created_at')),
    codeCount: jsonInt(json, 'code_count'),
    redeemedCount: jsonInt(json, 'redeemed_count'),
  );
}

ActivationCode _code(Map<String, Object?> json) => ActivationCode(
  id: jsonString(json, 'id'),
  code: jsonString(json, 'code'),
  redeemedAt: jsonOptDate(json, 'redeemed_at'),
  studentName: jsonOptString(json, 'student_name'),
  studentEmail: jsonOptString(json, 'student_email'),
);

Map<String, Object?> _map(Object? raw, String what) {
  if (raw is! Map) throw FormatException(what);
  return raw.cast<String, Object?>();
}
