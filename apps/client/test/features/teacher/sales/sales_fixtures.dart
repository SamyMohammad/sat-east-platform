import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/payment_request_model.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_request.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';

/// A valid 1x1 PNG.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// One `list_payment_requests` row; override any key.
Map<String, Object?> requestJson({
  String id = 'o1',
  String status = 'under_review',
  Object? proof = _defaultProof,
  Map<String, Object?> extra = const {},
}) => {
  'order_id': id,
  'status': status,
  'student_id': 's-$id',
  'student_name': 'Sara Ali',
  'student_email': 'sara@example.com',
  'course_id': 'c1',
  'course_title': 'SAT Math',
  'amount_minor': 120000,
  'currency': 'EGP',
  'payment_method': 'instapay',
  'target_test_date': '2027-03-13',
  'created_at': '2026-12-09T10:00:00Z',
  'decided_at': null,
  'reject_reason': null,
  'proof': identical(proof, _defaultProof)
      ? {
          'reference': 'REF-$id',
          'sender': '01012345678',
          'screenshot_path': 'u/$id/proof_1.png',
          'created_at': '2026-12-09T11:30:00Z',
        }
      : proof,
  ...extra,
};

const Object _defaultProof = Object();

PaymentRequest request({
  String id = 'o1',
  String status = 'under_review',
  Object? proof = _defaultProof,
  Map<String, Object?> extra = const {},
}) => paymentRequestFromJson(
  requestJson(id: id, status: status, proof: proof, extra: extra),
);

PaymentRequestsPage pageOf(
  List<PaymentRequest> rows, {
  int page = 1,
  int pageSize = 20,
  int? total,
}) => PaymentRequestsPage(
  total: total ?? rows.length,
  page: page,
  pageSize: pageSize,
  rows: rows,
);

class FakeSalesRepository implements SalesRepository {
  int pendingValue = 0;
  AppError? pendingError;
  Future<Result<int>>? pending;
  int pendingCalls = 0;

  /// Pages by `status?.wireName ?? 'all'` then page number.
  final Map<String, Map<int, PaymentRequestsPage>> pages = {};
  AppError? listError;
  Completer<Result<PaymentRequestsPage>>? listGate;
  final listCalls = <({OrderStatus? status, int page})>[];

  Result<void> decisionResult = const Success(null);
  final approved = <String>[];
  final rejected = <(String, String)>[];

  Result<Uint8List> proofResult = Success(Uint8List(0));
  final proofCalls = <String>[];

  @override
  Future<Result<int>> pendingCount() async {
    pendingCalls++;
    if (pending case final future?) return future;
    return pendingError == null
        ? Success(pendingValue)
        : Failure(pendingError!);
  }

  @override
  Future<Result<PaymentRequestsPage>> listRequests({
    required OrderStatus? status,
    required int page,
  }) async {
    listCalls.add((status: status, page: page));
    if (listGate case final gate?) return gate.future;
    if (listError case final error?) return Failure(error);
    final found = pages[status?.wireName ?? 'all']?[page];
    return Success(found ?? pageOf(const [], page: page));
  }

  @override
  Future<Result<void>> approve(String orderId) async {
    approved.add(orderId);
    return decisionResult;
  }

  @override
  Future<Result<void>> reject(String orderId, String reason) async {
    rejected.add((orderId, reason));
    return decisionResult;
  }

  @override
  Future<Result<Uint8List>> downloadProof(String path) async {
    proofCalls.add(path);
    return proofResult;
  }
}

void registerSalesFakes({FakeSalesRepository? repository}) {
  final repo = repository ?? FakeSalesRepository();
  getIt
    ..registerFactory<SalesCountCubit>(() => SalesCountCubit(repo))
    ..registerFactory<PaymentRequestsCubit>(() => PaymentRequestsCubit(repo))
    ..registerFactory<RequestDecisionCubit>(() => RequestDecisionCubit(repo))
    ..registerFactory<ProofImageCubit>(() => ProofImageCubit(repo));
}

Future<void> unregisterSalesFakes() async {
  if (getIt.isRegistered<SalesCountCubit>()) {
    await getIt.unregister<SalesCountCubit>();
  }
  if (getIt.isRegistered<PaymentRequestsCubit>()) {
    await getIt.unregister<PaymentRequestsCubit>();
  }
  if (getIt.isRegistered<RequestDecisionCubit>()) {
    await getIt.unregister<RequestDecisionCubit>();
  }
  if (getIt.isRegistered<ProofImageCubit>()) {
    await getIt.unregister<ProofImageCubit>();
  }
}
