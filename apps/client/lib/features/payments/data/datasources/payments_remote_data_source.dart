import 'dart:math';
import 'dart:typed_data';

import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/features/payments/data/models/order_model.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Uploads one object to the `payment-proofs` bucket (wired in DI).
typedef ProofUploader =
    Future<void> Function(String path, Uint8List bytes, String contentType);

/// The signed-in user's id, or null when signed out.
typedef CurrentUserId = String? Function();

/// Reads the `settings` row for `refund_window_hours` (wired in DI).
typedef RefundWindowReader = Future<Map<String, dynamic>> Function();

const AppError _malformed = AppError(
  ErrorCodes.internal,
  'malformed rpc payload',
);
const String _chars = 'abcdefghijklmnopqrstuvwxyz0123456789';

// Returned (`{ok:false}`) business errors per RPC; anything else is malformed.
const Set<String> _createErrors = {
  ErrorCodes.courseNotFound,
  ErrorCodes.alreadyEnrolled,
  ErrorCodes.orderOpenExists,
  ErrorCodes.priceUnavailable,
  ErrorCodes.invalidCoupon,
};
const Set<String> _cancelErrors = {
  ErrorCodes.orderNotFound,
  ErrorCodes.orderNotOpen,
};
const Set<String> _proofErrors = {
  ErrorCodes.orderNotFound,
  ErrorCodes.orderNotOpen,
  ErrorCodes.orderExpired,
  ErrorCodes.proofMissing,
  ErrorCodes.duplicateReference,
};

class PaymentsRemoteDataSource {
  PaymentsRemoteDataSource(
    this._rpc,
    this._upload,
    this._userId, {
    required this._readRefundWindow,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  final RpcCaller _rpc;
  final ProofUploader _upload;
  final CurrentUserId _userId;
  final RefundWindowReader _readRefundWindow;
  final DateTime Function() _now;
  final Random _random;

  Future<Result<Order>> createOrder({
    required String courseId,
    required PaymentMethod method,
    required DateTime testDate,
    String? couponCode,
  }) => _call(
    'create_order',
    {
      'p_course_id': courseId,
      'p_method': method.wireName,
      'p_target_test_date': _calendarDate(testDate),
      'p_coupon_code': couponCode,
    },
    _createErrors,
    (json) {
      final order = json['order'];
      if (order is! Map) throw const FormatException('order');
      return orderFromJson({
        ...order.cast<String, Object?>(),
        'receiver': json['receiver'],
      });
    },
  );

  Future<Result<void>> cancelOrder(String orderId) =>
      _call('cancel_my_order', {'p_order_id': orderId}, _cancelErrors, (_) {});

  Future<Result<void>> submitProof({
    required String orderId,
    required String reference,
    required String sender,
    required String path,
  }) => _call(
    'submit_payment_proof',
    {
      'p_order_id': orderId,
      'p_reference': reference,
      'p_sender': sender,
      'p_screenshot_path': path,
    },
    _proofErrors,
    (_) {},
  );

  /// The refund window in hours (`settings.refund_window_hours`), readable by
  /// any signed-in user.
  Future<Result<int>> getRefundWindowHours() async {
    try {
      final value = (await _readRefundWindow())['value'];
      if (value is! num ||
          !value.isFinite ||
          value != value.truncateToDouble() ||
          value < 1) {
        return const Failure(_malformed);
      }
      return Success(value.toInt());
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<List<Order>>> getMyOrders({String? courseId}) async {
    try {
      final raw = await _rpc('get_my_orders', {'p_course_id': courseId});
      if (raw is! List) return const Failure(_malformed);
      return Success(
        List.unmodifiable(
          raw.map((row) {
            if (row is! Map) throw const FormatException('order');
            return orderFromJson(row.cast<String, Object?>());
          }),
        ),
      );
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on FormatException {
      return const Failure(_malformed);
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  /// Uploads [image] to `{uid}/{orderId}/proof_<epochMs>_<rand>.<ext>` and
  /// returns that path. Storage forbids overwrite, so every name is new.
  Future<Result<String>> uploadProof(String orderId, PickedImage image) async {
    final uid = _userId();
    if (uid == null) {
      return const Failure(AppError(ErrorCodes.notAuthenticated));
    }
    final ext = switch (image.mimeType) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => null,
    };
    if (ext == null) return const Failure(AppError(ErrorCodes.invalidFileType));
    final suffix = List.generate(
      6,
      (_) => _chars[_random.nextInt(_chars.length)],
    ).join();
    final path =
        '$uid/$orderId/proof_${_now().millisecondsSinceEpoch}_$suffix.$ext';
    try {
      await _upload(path, image.bytes, image.mimeType);
      return Success(path);
    } on StorageException catch (e) {
      return Failure(_mapStorage(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }

  Future<Result<T>> _call<T>(
    String fn,
    Map<String, Object?> params,
    Set<String> returnedErrors,
    T Function(Map<String, Object?> json) parse,
  ) async {
    try {
      final raw = await _rpc(fn, params);
      if (raw is! Map) return const Failure(_malformed);
      final json = raw.cast<String, Object?>();
      if (json['ok'] == false) {
        final error = json['error'];
        if (error is String && returnedErrors.contains(error)) {
          return Failure(AppError(error));
        }
        return const Failure(_malformed);
      }
      if (json['ok'] != true) return const Failure(_malformed);
      return Success(parse(json));
    } on PostgrestException catch (e) {
      return Failure(mapPostgrestException(e));
    } on FormatException {
      return const Failure(_malformed);
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }
}

// The bucket enforces size and MIME type; students cannot read the limit, so
// the rejection is mapped to a code instead of a number. The raw message is
// dropped because it can contain the object path.
AppError _mapStorage(StorageException e) {
  final status = e.statusCode;
  final text = '${e.error ?? ''} ${e.message}'.toLowerCase();
  if (status == '413' ||
      text.contains('too large') ||
      text.contains('exceeded')) {
    return const AppError(ErrorCodes.proofTooLarge);
  }
  if (status == '415' || text.contains('mime')) {
    return const AppError(ErrorCodes.invalidFileType);
  }
  return const AppError(ErrorCodes.internal);
}

// A test date is a calendar day; converting to UTC could change the chosen day.
String _calendarDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
