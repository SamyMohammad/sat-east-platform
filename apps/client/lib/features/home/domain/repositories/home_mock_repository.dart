import 'package:sat_east_client/core/errors/result.dart';

// Domain port for the running mock shown on Home.
// ignore: one_member_abstracts
abstract interface class HomeMockRepository {
  Future<Result<String?>> activeGroup(String courseId);
}
