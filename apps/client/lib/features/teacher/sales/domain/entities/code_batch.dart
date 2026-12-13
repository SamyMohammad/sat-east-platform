import 'package:equatable/equatable.dart';

/// One generator call: a label, a course and its codes' counts.
class CodeBatch extends Equatable {
  const CodeBatch({
    required this.batchId,
    required this.courseId,
    required this.createdAt,
    required this.codeCount,
    required this.redeemedCount,
    this.courseTitle,
    this.note,
  });

  final String batchId;
  final String courseId;
  final String? courseTitle;

  /// The label the teacher gave it; null for batches made before labels.
  final String? note;
  final DateTime createdAt;
  final int codeCount;
  final int redeemedCount;

  @override
  List<Object?> get props => [
    batchId,
    courseId,
    courseTitle,
    note,
    createdAt,
    codeCount,
    redeemedCount,
  ];
}

class CodeBatchesPage extends Equatable {
  CodeBatchesPage({
    required this.total,
    required this.page,
    required this.pageSize,
    required this.maxCount,
    required List<CodeBatch> rows,
  }) : rows = List.unmodifiable(rows);

  final int total;
  final int page;
  final int pageSize;

  /// The most codes one batch may hold (`code_batch_max`).
  final int maxCount;
  final List<CodeBatch> rows;

  bool get hasNext => page * pageSize < total;
  bool get hasPrevious => page > 1;
  int get start => rows.isEmpty ? 0 : (page - 1) * pageSize + 1;
  int get end => rows.isEmpty ? 0 : start + rows.length - 1;

  @override
  List<Object?> get props => [total, page, pageSize, maxCount, rows];
}

/// One activation code. Redeemed means [redeemedAt] is set: deleting the
/// student clears the name and email but not the date.
class ActivationCode extends Equatable {
  const ActivationCode({
    required this.id,
    required this.code,
    this.redeemedAt,
    this.studentName,
    this.studentEmail,
  });

  final String id;
  final String code;
  final DateTime? redeemedAt;
  final String? studentName;
  final String? studentEmail;

  bool get isRedeemed => redeemedAt != null;

  /// Groups of four joined by dashes, as students can type it.
  String get display {
    final groups = <String>[];
    for (var i = 0; i < code.length; i += 4) {
      groups.add(code.substring(i, i + 4 > code.length ? code.length : i + 4));
    }
    return groups.join('-');
  }

  @override
  List<Object?> get props => [id, code, redeemedAt, studentName, studentEmail];

  // A code is a secret until it is redeemed: it must not reach logs (S4-9).
  @override
  bool? get stringify => false;
}

class CodeBatchDetail extends Equatable {
  CodeBatchDetail({required this.batch, required List<ActivationCode> codes})
    : codes = List.unmodifiable(codes);

  final CodeBatch batch;
  final List<ActivationCode> codes;

  List<ActivationCode> get unusedCodes => [
    for (final code in codes)
      if (!code.isRedeemed) code,
  ];

  @override
  List<Object?> get props => [batch, codes];

  @override
  bool? get stringify => false;
}
