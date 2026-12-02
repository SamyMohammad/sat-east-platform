import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/secure_screen/data/capture_event_remote_data_source.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event_repository.dart';

class CaptureEventRepositoryImpl implements CaptureEventRepository {
  CaptureEventRepositoryImpl(this._remote);

  final CaptureEventRemoteDataSource _remote;

  @override
  Future<Result<void>> log(CaptureEvent event, {required String route}) =>
      _remote.log(event, route: route);
}
