import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';

abstract interface class ActivationCodesRepository {
  Future<Result<CodeBatchesPage>> listBatches(int page);

  /// `invalid_input` means the batch does not exist.
  Future<Result<CodeBatchDetail>> getBatch(String id);

  /// Makes a batch; the value is its id.
  Future<Result<String>> generate({
    required String courseId,
    required int count,
    required String label,
  });
}
