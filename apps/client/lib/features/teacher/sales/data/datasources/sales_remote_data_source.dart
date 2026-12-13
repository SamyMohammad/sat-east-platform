import 'dart:typed_data';

import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/assistant_model.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/course_price_model.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/payment_request_model.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/transfer_details_model.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/course_price.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Downloads one object of the `payment-proofs` bucket (wired in DI).
typedef ProofDownloader = Future<Uint8List> Function(String path);

/// Sales RPCs. Maps boundary exceptions to an [AppError] (A.3).
class SalesRemoteDataSource {
  SalesRemoteDataSource(this._rpc, this._download);

  final RpcCaller _rpc;
  final ProofDownloader _download;

  /// `total` of the first `under_review` page: no dedicated count RPC (S3-4).
  Future<Result<int>> pendingCount() => _call(
    'list_payment_requests',
    const {'p_status': 'under_review', 'p_page': 1},
    _totalFromJson,
  );

  /// A null [status] sends `p_status: null`, which lists every status.
  Future<Result<PaymentRequestsPage>> listRequests({
    required OrderStatus? status,
    required int page,
  }) => _call(
    'list_payment_requests',
    {'p_status': status?.wireName, 'p_page': page},
    paymentRequestsPageFromJson,
  );

  Future<Result<void>> approve(String orderId) => _call(
    'approve_payment_request',
    {'p_order_id': orderId},
    _expectOk,
  );

  Future<Result<void>> reject(String orderId, String reason) => _call(
    'reject_payment_request',
    {'p_order_id': orderId, 'p_reason': reason},
    _expectOk,
  );

  Future<Result<List<CoursePrice>>> listPrices() =>
      _call('teacher_list_prices', const {}, coursePricesFromJson);

  Future<Result<void>> setPrice(String courseId, int amountMinor) => _call(
    'teacher_set_price',
    {'p_course_id': courseId, 'p_amount_minor': amountMinor},
    _expectOk,
  );

  Future<Result<TransferDetails>> getPaymentSettings() => _call(
    'teacher_get_payment_settings',
    const {},
    transferDetailsFromJson,
  );

  Future<Result<TransferDetails>> savePaymentSettings(
    TransferDetails details,
  ) => _call(
    'teacher_save_payment_settings',
    {'p_methods': transferDetailsToJson(details)},
    transferDetailsFromJson,
  );

  Future<Result<List<Assistant>>> listAssistants() =>
      _call('teacher_list_assistants', const {}, assistantsFromJson);

  Future<Result<void>> setAssistant(String email, {required bool enabled}) =>
      _call(
        'teacher_set_assistant',
        {'p_email': email, 'p_enabled': enabled},
        _expectOk,
      );

  Future<Result<Uint8List>> downloadProof(String path) async {
    try {
      return Success(await _download(path));
    } on StorageException catch (e) {
      return Failure(_mapStorage(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<T>> _call<T>(
    String fn,
    Map<String, Object?> params,
    T Function(Object?) parse,
  ) async {
    try {
      return Success(parse(await _rpc(fn, params)));
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on FormatException {
      return const Failure(AppError(ErrorCodes.internal));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }
}

int _totalFromJson(Object? json) {
  if (json case {'total': final int total} when total >= 0) return total;
  throw const FormatException('list_payment_requests: bad total');
}

// Decision RPCs raise on failure, so success is `{ok: true, ...}`.
void _expectOk(Object? json) {
  if (json case {'ok': true}) return;
  throw const FormatException('decision: bad payload');
}

// A deleted or purged object is expected, not a fault. The raw message is
// dropped because it can contain the object path.
AppError _mapStorage(StorageException e) {
  final text = '${e.error ?? ''} ${e.message}'.toLowerCase();
  if (e.statusCode == '404' || text.contains('not found')) {
    return const AppError(ErrorCodes.proofNotFound);
  }
  return const AppError(ErrorCodes.internal);
}
