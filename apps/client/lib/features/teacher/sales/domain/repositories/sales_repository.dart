import 'package:sat_east_client/core/errors/result.dart';

/// Payment review for the teacher Sales area (PAY-03). Later tasks add the
/// request list, decisions, prices and assistants here.
// Grows with the requests, prices and assistants tabs (tasks 4-6).
// ignore: one_member_abstracts
abstract interface class SalesRepository {
  /// Requests waiting for a decision (`under_review`).
  Future<Result<int>> pendingCount();
}
