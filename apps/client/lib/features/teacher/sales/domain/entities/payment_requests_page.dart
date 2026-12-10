import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_request.dart';

class PaymentRequestsPage extends Equatable {
  PaymentRequestsPage({
    required this.total,
    required this.page,
    required this.pageSize,
    required List<PaymentRequest> rows,
  }) : rows = List.unmodifiable(rows);

  final int total;
  final int page;
  final int pageSize;
  final List<PaymentRequest> rows;

  bool get hasNext => page * pageSize < total;
  bool get hasPrevious => page > 1;
  int get start => rows.isEmpty ? 0 : (page - 1) * pageSize + 1;
  int get end => rows.isEmpty ? 0 : start + rows.length - 1;

  /// The row with [orderId], or null when it is not on this page.
  PaymentRequest? byId(String? orderId) {
    if (orderId == null) return null;
    for (final row in rows) {
      if (row.orderId == orderId) return row;
    }
    return null;
  }

  @override
  List<Object?> get props => [total, page, pageSize, rows];
}
