import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/home/data/datasources/home_mock_remote_data_source.dart';
import 'package:sat_east_client/features/home/domain/repositories/home_mock_repository.dart';

class HomeMockRepositoryImpl implements HomeMockRepository {
  HomeMockRepositoryImpl(this._source);
  final HomeMockRemoteDataSource _source;

  @override
  Future<Result<String?>> activeGroup(String courseId) =>
      _source.activeGroup(courseId);
}
