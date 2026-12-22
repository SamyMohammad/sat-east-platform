import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/questions/domain/entities/question_draft.dart';
import 'package:sat_east_client/features/teacher/questions/domain/entities/question_save_result.dart';
import 'package:sat_east_client/features/teacher/questions/domain/entities/regrade.dart';

abstract interface class QuestionEditorRepository {
  Future<Result<QuestionDraft>> get(String id);
  Future<Result<QuestionSaveResult>> save(QuestionDraft draft);

  /// Counts the submitted attempts a corrected key would change (GRD-04).
  Future<Result<RegradePreview>> regradePreview(String id);

  /// Regrades them; fails with `version_conflict` if the question moved on
  /// from [version].
  Future<Result<RegradeResult>> regrade(String id, int version);
}
