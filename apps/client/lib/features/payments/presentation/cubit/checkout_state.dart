import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/course_page.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';

/// Why the student is starting a new request.
enum CheckoutNotice { previousExpired, previousCancelled }

/// The receipt image picked but not yet sent.
class ProofDraft extends Equatable {
  const ProofDraft([this.image]);

  final PickedImage? image;

  @override
  List<Object?> get props => [image?.name, image?.size, image?.mimeType];
}

sealed class CheckoutState extends Equatable {
  const CheckoutState();

  @override
  List<Object?> get props => const [];
}

final class CheckoutLoading extends CheckoutState {
  const CheckoutLoading();
}

final class CheckoutFailed extends CheckoutState {
  const CheckoutFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}

/// States with a form the student can submit. [isSubmitting] is true while a
/// server call runs; [actionError] is the last failed action (cleared by the
/// next one). Presentation maps the code to copy.
sealed class CheckoutActionable extends CheckoutState {
  const CheckoutActionable({this.isSubmitting = false, this.actionError});

  final bool isSubmitting;
  final AppError? actionError;

  CheckoutActionable withAction({
    required bool isSubmitting,
    AppError? actionError,
  });
}

final class CheckoutChoose extends CheckoutActionable {
  const CheckoutChoose({
    required this.course,
    required this.price,
    this.notice,
    this.refundWindowHours,
    super.isSubmitting,
    super.actionError,
  });

  final CoursePage course;
  final Price price;
  final CheckoutNotice? notice;

  /// `settings.refund_window_hours`; null when it could not be read.
  final int? refundWindowHours;

  @override
  CheckoutChoose withAction({
    required bool isSubmitting,
    AppError? actionError,
  }) => CheckoutChoose(
    course: course,
    price: price,
    notice: notice,
    refundWindowHours: refundWindowHours,
    isSubmitting: isSubmitting,
    actionError: actionError,
  );

  @override
  List<Object?> get props => [
    course,
    price,
    notice,
    refundWindowHours,
    isSubmitting,
    actionError,
  ];
}

/// Shared by awaiting-payment and rejected: both can send a proof.
sealed class CheckoutProofable extends CheckoutActionable {
  const CheckoutProofable({
    required this.order,
    required this.proofDraft,
    super.isSubmitting,
    super.actionError,
  });

  final Order order;
  final ProofDraft proofDraft;

  CheckoutProofable withDraft(ProofDraft draft);

  @override
  List<Object?> get props => [order, proofDraft, isSubmitting, actionError];
}

final class CheckoutAwaitingPayment extends CheckoutProofable {
  const CheckoutAwaitingPayment({
    required super.order,
    required this.receiver,
    super.proofDraft = const ProofDraft(),
    super.isSubmitting,
    super.actionError,
  });

  final Receiver receiver;

  @override
  CheckoutAwaitingPayment withAction({
    required bool isSubmitting,
    AppError? actionError,
  }) => CheckoutAwaitingPayment(
    order: order,
    receiver: receiver,
    proofDraft: proofDraft,
    isSubmitting: isSubmitting,
    actionError: actionError,
  );

  @override
  CheckoutAwaitingPayment withDraft(ProofDraft draft) =>
      CheckoutAwaitingPayment(
        order: order,
        receiver: receiver,
        proofDraft: draft,
      );

  @override
  List<Object?> get props => [...super.props, receiver];
}

final class CheckoutRejected extends CheckoutProofable {
  const CheckoutRejected({
    required super.order,
    super.proofDraft = const ProofDraft(),
    super.isSubmitting,
    super.actionError,
  });

  @override
  CheckoutRejected withAction({
    required bool isSubmitting,
    AppError? actionError,
  }) => CheckoutRejected(
    order: order,
    proofDraft: proofDraft,
    isSubmitting: isSubmitting,
    actionError: actionError,
  );

  @override
  CheckoutRejected withDraft(ProofDraft draft) =>
      CheckoutRejected(order: order, proofDraft: draft);
}

final class CheckoutUnderReview extends CheckoutState {
  const CheckoutUnderReview(this.order, {this.actionError});

  final Order order;

  /// Set when a manual refresh failed.
  final AppError? actionError;

  @override
  List<Object?> get props => [order, actionError];
}

final class CheckoutEnrolled extends CheckoutState {
  const CheckoutEnrolled(this.course);

  final CoursePage course;

  @override
  List<Object?> get props => [course];
}
