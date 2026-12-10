import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';

/// Query value for the "All" filter.
const String _allStatus = 'all';

/// Filter and page a Requests URL restores, so the list and the
/// full-screen detail agree on which page an order is on.
typedef RequestsQuery = ({OrderStatus? status, int page});

const RequestsQuery defaultRequestsQuery = (
  status: OrderStatus.underReview,
  page: 1,
);

/// Reads `status` (`all` or a wire name, never `cancelled`) and `page`;
/// anything unusable falls back to the default.
RequestsQuery parseRequestsQuery(Map<String, String> query) {
  final raw = query['status'];
  final parsed = raw == null ? null : OrderStatus.tryParse(raw);
  final status = raw == _allStatus
      ? null
      : (parsed == null || parsed == OrderStatus.cancelled)
      ? defaultRequestsQuery.status
      : parsed;
  final page = int.tryParse(query['page'] ?? '');
  return (status: status, page: page != null && page >= 1 ? page : 1);
}

Map<String, String> _query(OrderStatus? status, int page) => {
  'status': status?.wireName ?? _allStatus,
  'page': '$page',
};

String requestsListLocation(OrderStatus? status, int page) => Uri(
  path: AppRoutes.teacherSalesRequests,
  queryParameters: _query(status, page),
).toString();

String requestDetailLocation(String orderId, OrderStatus? status, int page) =>
    Uri(
      path: AppRoutes.teacherSalesRequest(orderId),
      queryParameters: _query(status, page),
    ).toString();
