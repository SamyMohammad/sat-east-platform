import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/activation_codes_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/activation_codes_repository.dart';

class ActivationCodesRepositoryImpl implements ActivationCodesRepository {
  ActivationCodesRepositoryImpl(this._remote);

  final ActivationCodesRemoteDataSource _remote;

  @override
  Future<Result<CodeBatchesPage>> listBatches(int page) =>
      _remote.listBatches(page);

  @override
  Future<Result<CodeBatchDetail>> getBatch(String id) => _remote.getBatch(id);

  @override
  Future<Result<String>> generate({
    required String courseId,
    required int count,
    required String label,
  }) => _remote.generate(courseId: courseId, count: count, label: label);
}
