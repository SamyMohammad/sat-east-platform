import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/payment_request_model.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/course_price.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_request.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/assistants_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/course_prices_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/refund_window_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_cubit.dart';
import 'package:sat_east_client/features/teacher/settings/domain/entities/setting_spec.dart';

import '../settings/settings_fixtures.dart';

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

/// One `teacher_list_prices` row; override any key.
Map<String, Object?> coursePriceJson({
  String id = 'c1',
  String title = 'SAT Math',
  bool published = true,
  Object? amount = 120000,
  Object? currency = 'EGP',
}) => {
  'course_id': id,
  'code': 'CODE-$id',
  'title': title,
  'is_published': published,
  'amount_minor': amount,
  'currency': amount == null ? null : currency,
};

CoursePrice coursePrice({
  String id = 'c1',
  String title = 'SAT Math',
  bool published = true,
  int? amount = 120000,
}) => CoursePrice(
  courseId: id,
  code: 'CODE-$id',
  title: title,
  isPublished: published,
  amountMinor: amount,
  currency: amount == null ? null : 'EGP',
);

const sampleTransfer = TransferDetails(
  instapay: InstapayReceiver(ipa: 'sara@instapay', receiverName: 'Sara Ali'),
  wallet: WalletReceiver(
    number: '01012345678',
    provider: 'Vodafone Cash',
    receiverName: 'Sara Ali',
  ),
);

Map<String, Object?> assistantJson({
  String id = 'u1',
  String? name = 'Omar Hassan',
  String email = 'omar@example.com',
  String? since = '2026-12-01T09:00:00Z',
}) => {'user_id': id, 'name': name, 'email': email, 'since': since};

Assistant assistant({
  String id = 'u1',
  String name = 'Omar Hassan',
  String email = 'omar@example.com',
}) => Assistant(
  userId: id,
  name: name,
  email: email,
  since: DateTime.utc(2026, 12, 1, 9),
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
  final notified = <(String, PaymentEmailEvent)>[];
  Result<void> notifyResult = const Success(null);
  final refunded = <String>[];

  Result<Uint8List> proofResult = Success(Uint8List(0));
  final proofCalls = <String>[];

  List<CoursePrice> prices = [];
  AppError? pricesError;
  Completer<Result<List<CoursePrice>>>? pricesGate;
  int pricesCalls = 0;
  Result<void> setPriceResult = const Success(null);
  Completer<Result<void>>? setPriceGate;
  final priceSets = <(String, int)>[];

  TransferDetails transfer = TransferDetails.empty;
  AppError? transferError;
  Completer<Result<TransferDetails>>? transferGate;
  AppError? saveTransferError;
  Completer<Result<TransferDetails>>? saveTransferGate;
  final transferSaves = <TransferDetails>[];

  List<Assistant> assistants = [];
  AppError? assistantsError;
  int assistantsCalls = 0;
  Result<void> setAssistantResult = const Success(null);
  Completer<Result<void>>? setAssistantGate;
  final assistantSets = <(String, bool)>[];

  @override
  Future<Result<List<CoursePrice>>> listPrices() async {
    pricesCalls++;
    if (pricesGate case final gate?) return gate.future;
    if (pricesError case final error?) return Failure(error);
    return Success(List.of(prices));
  }

  @override
  Future<Result<void>> setPrice(String courseId, int amountMinor) async {
    priceSets.add((courseId, amountMinor));
    if (setPriceGate case final gate?) return gate.future;
    return setPriceResult;
  }

  @override
  Future<Result<TransferDetails>> getPaymentSettings() async {
    if (transferGate case final gate?) return gate.future;
    if (transferError case final error?) return Failure(error);
    return Success(transfer);
  }

  @override
  Future<Result<TransferDetails>> savePaymentSettings(
    TransferDetails details,
  ) async {
    transferSaves.add(details);
    if (saveTransferGate case final gate?) return gate.future;
    if (saveTransferError case final error?) return Failure(error);
    transfer = details;
    return Success(details);
  }

  @override
  Future<Result<List<Assistant>>> listAssistants() async {
    assistantsCalls++;
    if (assistantsError case final error?) return Failure(error);
    return Success(List.of(assistants));
  }

  @override
  Future<Result<void>> setAssistant(
    String email, {
    required bool enabled,
  }) async {
    assistantSets.add((email, enabled));
    if (setAssistantGate case final gate?) return gate.future;
    return setAssistantResult;
  }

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
  Future<Result<void>> notifyPayment(
    String orderId,
    PaymentEmailEvent event,
  ) async {
    notified.add((orderId, event));
    return notifyResult;
  }

  @override
  Future<Result<void>> reject(String orderId, String reason) async {
    rejected.add((orderId, reason));
    return decisionResult;
  }

  @override
  Future<Result<void>> refund(String orderId) async {
    refunded.add(orderId);
    return decisionResult;
  }

  @override
  Future<Result<Uint8List>> downloadProof(String path) async {
    proofCalls.add(path);
    return proofResult;
  }
}

/// The settings the refund window cubit reads: `refund_window_hours` = [hours].
List<SettingSpec> refundWindowSpecs({int hours = 24}) => [
  SettingSpec(
    key: RefundWindowCubit.settingKey,
    group: 'Payments',
    label: 'Refund window',
    unit: 'hours',
    min: 0,
    max: 168,
    value: hours,
  ),
];

/// [now] is the clock of the refund window cubit; [settings] feeds it.
void registerSalesFakes({
  FakeSalesRepository? repository,
  FakeTeacherSettingsRepository? settings,
  DateTime Function()? now,
}) {
  final repo = repository ?? FakeSalesRepository();
  final settingsRepo = settings ?? FakeTeacherSettingsRepository();
  getIt
    ..registerFactory<RefundWindowCubit>(
      () => RefundWindowCubit(settingsRepo, now: now),
    )
    ..registerFactory<SalesCountCubit>(() => SalesCountCubit(repo))
    ..registerFactory<PaymentRequestsCubit>(() => PaymentRequestsCubit(repo))
    ..registerFactory<RequestDecisionCubit>(() => RequestDecisionCubit(repo))
    ..registerFactory<ProofImageCubit>(() => ProofImageCubit(repo))
    ..registerFactory<CoursePricesCubit>(() => CoursePricesCubit(repo))
    ..registerFactory<TransferDetailsCubit>(() => TransferDetailsCubit(repo))
    ..registerFactory<AssistantsCubit>(() => AssistantsCubit(repo));
}

Future<void> unregisterSalesFakes() async {
  if (getIt.isRegistered<RefundWindowCubit>()) {
    await getIt.unregister<RefundWindowCubit>();
  }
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
  if (getIt.isRegistered<CoursePricesCubit>()) {
    await getIt.unregister<CoursePricesCubit>();
  }
  if (getIt.isRegistered<TransferDetailsCubit>()) {
    await getIt.unregister<TransferDetailsCubit>();
  }
  if (getIt.isRegistered<AssistantsCubit>()) {
    await getIt.unregister<AssistantsCubit>();
  }
}
