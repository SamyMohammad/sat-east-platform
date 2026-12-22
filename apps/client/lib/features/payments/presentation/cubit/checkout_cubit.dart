import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/course_page.dart';
import 'package:sat_east_client/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_method.dart';
import 'package:sat_east_client/features/payments/domain/entities/purchase_status.dart';
import 'package:sat_east_client/features/payments/domain/payment_limits.dart';
import 'package:sat_east_client/features/payments/domain/repositories/payments_repository.dart';
import 'package:sat_east_client/features/payments/domain/usecases/get_course_purchase_status.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_state.dart';

/// Drives the one-screen checkout: the screen follows the order state from the
/// server. Validation here is UX only; the server re-validates.
class CheckoutCubit extends Cubit<CheckoutState> {
  CheckoutCubit({
    required this._catalogue,
    required this._payments,
    required this._purchaseStatus,
    required this._filePicker,
    required this._now,
  }) : super(const CheckoutLoading());

  final CatalogueRepository _catalogue;
  final PaymentsRepository _payments;
  final GetCoursePurchaseStatus _purchaseStatus;
  final FilePickerService _filePicker;
  final DateTime Function() _now;

  CoursePage? _course;
  int _loadVersion = 0;

  Future<void> load(String slug) async {
    _course = null;
    final version = ++_loadVersion;
    if (isClosed) return;
    emit(const CheckoutLoading());
    final page = await _catalogue.getCoursePage(slug);
    if (isClosed || version != _loadVersion) return;
    switch (page) {
      case Failure(:final error):
        emit(CheckoutFailed(error));
      case Success(:final value):
        _course = value;
        await _resolve(value);
    }
  }

  /// Re-reads the order state without the loading screen; a failure keeps the
  /// current state and sets `actionError` where the state has room for it.
  Future<void> refresh() async {
    final course = _course;
    final current = state;
    if (course == null || current is CheckoutLoading) return;
    if (current is CheckoutActionable && current.isSubmitting) return;
    await _resolve(course, keep: current);
  }

  Future<void> createOrder(
    PaymentMethod method,
    DateTime testDate, {
    String? coupon,
  }) async {
    final current = state;
    if (isClosed || current is! CheckoutChoose || current.isSubmitting) return;
    if (!_testDateInRange(testDate)) {
      emit(
        current.withAction(
          isSubmitting: false,
          actionError: const AppError(ErrorCodes.invalidInput),
        ),
      );
      return;
    }
    emit(current.withAction(isSubmitting: true));
    final trimmed = coupon?.trim();
    final result = await _payments.createOrder(
      courseId: current.course.id,
      method: method,
      testDate: testDate,
      couponCode: trimmed == null || trimmed.isEmpty ? null : trimmed,
    );
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        final receiver = value.receiver;
        if (receiver == null || value.status != OrderStatus.awaitingPayment) {
          // Unexpected shape: let the server state decide what to show.
          await _resolve(current.course);
          return;
        }
        emit(CheckoutAwaitingPayment(order: value, receiver: receiver));
      case Failure(:final error):
        if (error.code == ErrorCodes.orderOpenExists) {
          await _resolve(current.course);
          return;
        }
        emit(current.withAction(isSubmitting: false, actionError: error));
    }
  }

  /// Cancels the open request while it is still awaiting payment.
  Future<void> cancelOrder() async {
    final current = state;
    final course = _course;
    if (isClosed ||
        course == null ||
        current is! CheckoutAwaitingPayment ||
        current.isSubmitting) {
      return;
    }
    emit(current.withAction(isSubmitting: true));
    final result = await _payments.cancelOrder(current.order.id);
    if (isClosed) return;
    switch (result) {
      case Success():
        await _resolve(course, keep: current);
      case Failure(:final error):
        if (error.code == ErrorCodes.orderNotOpen ||
            error.code == ErrorCodes.orderNotFound) {
          await _resolve(course);
          return;
        }
        emit(current.withAction(isSubmitting: false, actionError: error));
    }
  }

  Future<void> pickProof() async {
    final current = state;
    if (isClosed || current is! CheckoutProofable || current.isSubmitting) {
      return;
    }
    final picked = await _filePicker.pickImage();
    if (isClosed) return;
    // The state may have moved on while the picker was open: drop the result.
    final latest = state;
    if (latest is! CheckoutProofable || latest.order.id != current.order.id) {
      return;
    }
    switch (picked) {
      case Success(:final value):
        emit(latest.withDraft(ProofDraft(value)));
      case Failure(:final error):
        // Closing the picker is not an error.
        if (error.code == ErrorCodes.cancelled) return;
        emit(latest.withAction(isSubmitting: false, actionError: error));
    }
  }

  Future<void> submitProof(String reference, String sender) async {
    final current = state;
    final course = _course;
    if (isClosed ||
        course == null ||
        current is! CheckoutProofable ||
        current.isSubmitting) {
      return;
    }
    final image = current.proofDraft.image;
    final ref = reference.trim();
    final from = sender.trim();
    if (image == null) {
      emit(
        current.withAction(
          isSubmitting: false,
          actionError: const AppError(ErrorCodes.proofMissing),
        ),
      );
      return;
    }
    if (!_inRange(
          ref,
          PaymentLimits.referenceMin,
          PaymentLimits.referenceMax,
        ) ||
        !_inRange(from, PaymentLimits.senderMin, PaymentLimits.senderMax)) {
      emit(
        current.withAction(
          isSubmitting: false,
          actionError: const AppError(ErrorCodes.invalidInput),
        ),
      );
      return;
    }
    emit(current.withAction(isSubmitting: true));
    final result = await _payments.submitProof(
      orderId: current.order.id,
      reference: ref,
      sender: from,
      proof: image,
    );
    if (isClosed) return;
    switch (result) {
      case Success():
        // Fire and forget: a failed email never blocks the checkout flow.
        unawaited(
          _payments.notifyPayment(
            current.order.id,
            PaymentEmailEvent.requested,
          ),
        );
        await _resolve(course, keep: current);
      case Failure(:final error):
        if (error.code == ErrorCodes.orderExpired ||
            error.code == ErrorCodes.orderNotOpen ||
            error.code == ErrorCodes.orderNotFound) {
          await _resolve(course);
          return;
        }
        emit(current.withAction(isSubmitting: false, actionError: error));
    }
  }

  Future<void> _resolve(CoursePage course, {CheckoutState? keep}) async {
    final version = _loadVersion;
    final status = await _purchaseStatus(course.id);
    if (isClosed || version != _loadVersion) return;
    switch (status) {
      case Failure(:final error):
        _emitFailure(error, keep);
      case Success(:final value):
        switch (value) {
          case PurchaseEnrolled():
            emit(CheckoutEnrolled(course));
          case PurchaseUnderReview(:final order):
            emit(CheckoutUnderReview(order));
          case PurchaseRejected(:final order):
            emit(CheckoutRejected(order: order, proofDraft: _draftOf(keep)));
          case PurchaseAwaitingPayment(:final order):
            final receiver = order.receiver;
            if (receiver == null) {
              _emitFailure(const AppError(ErrorCodes.internal), keep);
              return;
            }
            emit(
              CheckoutAwaitingPayment(
                order: order,
                receiver: receiver,
                proofDraft: _draftOf(keep),
              ),
            );
          case PurchaseNone():
            await _emitChoose(course, version);
        }
    }
  }

  Future<void> _emitChoose(CoursePage course, int version) async {
    final price = course.price;
    if (price == null) {
      emit(const CheckoutFailed(AppError(ErrorCodes.priceUnavailable)));
      return;
    }
    // The notice and the refund window are niceties: if either cannot be
    // read, show no notice / the generic refund copy.
    final (orders, window) = await (
      _payments.getMyOrders(courseId: course.id),
      _payments.getRefundWindowHours(),
    ).wait;
    if (isClosed || version != _loadVersion) return;
    emit(
      CheckoutChoose(
        course: course,
        price: price,
        notice: switch (orders) {
          Success(:final value) => _noticeFor(value, course.id),
          Failure() => null,
        },
        refundWindowHours: switch (window) {
          Success(:final value) => value,
          Failure() => null,
        },
      ),
    );
  }

  // The list is newest first; only the latest order matters here.
  static CheckoutNotice? _noticeFor(List<Order> orders, String courseId) {
    for (final order in orders) {
      if (order.courseId != courseId) continue;
      return switch (order.status) {
        OrderStatus.expired => CheckoutNotice.previousExpired,
        OrderStatus.cancelled => CheckoutNotice.previousCancelled,
        _ => null,
      };
    }
    return null;
  }

  void _emitFailure(AppError error, CheckoutState? keep) {
    switch (keep) {
      case CheckoutActionable():
        emit(keep.withAction(isSubmitting: false, actionError: error));
      case CheckoutUnderReview():
        emit(CheckoutUnderReview(keep.order, actionError: error));
      case _:
        emit(CheckoutFailed(error));
    }
  }

  static ProofDraft _draftOf(CheckoutState? keep) =>
      keep is CheckoutProofable ? keep.proofDraft : const ProofDraft();

  static bool _inRange(String value, int min, int max) =>
      value.length >= min && value.length <= max;

  // Server range: yesterday .. today + test_date_max_days. The default bound
  // is UX only; the server is authoritative.
  bool _testDateInRange(DateTime date) {
    final now = _now();
    final day = DateTime(date.year, date.month, date.day);
    final min = DateTime(now.year, now.month, now.day - 1);
    final max = DateTime(
      now.year,
      now.month,
      now.day + PaymentLimits.testDateMaxDaysDefault,
    );
    return !day.isBefore(min) && !day.isAfter(max);
  }
}
