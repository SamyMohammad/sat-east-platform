import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/refund_window_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/request_detail.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/request_list.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/requests_location.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

/// The Requests tab (PAY-03). At the shell's expanded breakpoint the list and
/// the detail sit side by side; below it a row opens the full-screen detail
/// route, which is this tab again with [orderId] set. Needs a
/// [SalesCountCubit] above it (the shell provides it).
class RequestsTab extends StatelessWidget {
  const RequestsTab({
    super.key,
    this.initialStatus = OrderStatus.underReview,
    this.initialPage = 1,
    this.orderId,
    this.canRefund = false,
  });

  /// From route query parameters (`status`, `page`) and path (`orderId`).
  factory RequestsTab.fromRoute({
    required Map<String, String> query,
    String? orderId,
    bool canRefund = false,
    Key? key,
  }) {
    final parsed = parseRequestsQuery(query);
    return RequestsTab(
      key: key,
      initialStatus: parsed.status,
      initialPage: parsed.page,
      orderId: orderId,
      canRefund: canRefund,
    );
  }

  /// Null lists every status.
  final OrderStatus? initialStatus;
  final int initialPage;

  /// The order opened by the detail route.
  final String? orderId;

  /// The teacher (not the assistant) may refund approved orders.
  final bool canRefund;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider<PaymentRequestsCubit>(
        create: (_) {
          final cubit = getIt<PaymentRequestsCubit>();
          unawaited(
            cubit.load(
              status: initialStatus,
              page: initialPage,
              selectedId: orderId,
            ),
          );
          return cubit;
        },
      ),
      BlocProvider<RequestDecisionCubit>(
        create: (_) => getIt<RequestDecisionCubit>(),
      ),
      if (canRefund)
        BlocProvider<RefundWindowCubit>(
          create: (_) {
            final cubit = getIt<RefundWindowCubit>();
            unawaited(cubit.load());
            return cubit;
          },
        ),
    ],
    child: _RequestsView(detailRoute: orderId != null, canRefund: canRefund),
  );
}

class _RequestsView extends StatelessWidget {
  const _RequestsView({required this.detailRoute, required this.canRefund});

  final bool detailRoute;
  final bool canRefund;

  bool _wide(BuildContext context) =>
      AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
      AppLayout.expanded;

  void _onDecision(BuildContext context, RequestDecisionState state) {
    final requests = context.read<PaymentRequestsCubit>();
    if (state.needsRefresh) {
      unawaited(requests.refresh());
      unawaited(context.read<SalesCountCubit>().refresh());
    }
    final message = switch (state) {
      RequestDecisionSucceeded(decision: RequestDecision.approve) =>
        SalesCopy.approved,
      RequestDecisionSucceeded(decision: RequestDecision.refund) =>
        SalesCopy.refunded,
      RequestDecisionSucceeded() => SalesCopy.rejected,
      RequestDecisionFailed(:final error) => SalesCopy.decisionError(
        error.code,
      ),
      _ => null,
    };
    if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message, textDirection: TextDirection.ltr)),
      );
    }
    // The full-screen detail has nothing left to show once decided.
    if (state.needsRefresh && detailRoute && !_wide(context)) {
      context.go(
        requestsListLocation(requests.state.status, requests.state.page),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocListener<RequestDecisionCubit, RequestDecisionState>(
        listener: _onDecision,
        child: _body(context),
      );

  Widget _body(BuildContext context) {
    final requests = context.read<PaymentRequestsCubit>();
    if (!_wide(context)) {
      if (detailRoute) return _FullScreenDetail(canRefund: canRefund);
      return RequestList(
        onOpen: (request) => context.go(
          requestDetailLocation(
            request.orderId,
            requests.state.status,
            requests.state.page,
          ),
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: RequestList(
            onOpen: (request) => requests.select(request.orderId),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(flex: 4, child: _DetailPane(canRefund: canRefund)),
      ],
    );
  }
}

/// Wide layout: the selected request, or a prompt.
class _DetailPane extends StatelessWidget {
  const _DetailPane({required this.canRefund});

  final bool canRefund;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<PaymentRequestsCubit, PaymentRequestsState>(
        builder: (context, state) {
          final selected = state.selected;
          if (selected == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpace.s6),
                child: Text(SalesCopy.selectPrompt),
              ),
            );
          }
          return RequestDetail(
            key: ValueKey(selected.orderId),
            request: selected,
            canRefund: canRefund,
          );
        },
      );
}

/// Narrow layout on the detail route.
class _FullScreenDetail extends StatelessWidget {
  const _FullScreenDetail({required this.canRefund});

  final bool canRefund;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<PaymentRequestsCubit, PaymentRequestsState>(
        builder: (context, state) {
          final back = requestsListLocation(state.status, state.page);
          final selected = state.selected;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => context.go(back),
                  icon: const Icon(AppIcons.back, size: AppSize.iconSmall),
                  label: const Text(SalesCopy.backToRequests),
                ),
              ),
              Expanded(
                child: switch (state.phase) {
                  RequestsPhase.loading => const SingleChildScrollView(
                    physics: NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.all(AppSpace.s4),
                    child: AppSkeleton(),
                  ),
                  RequestsPhase.error => SingleChildScrollView(
                    child: ErrorRetry(
                      title: SalesCopy.loadErrorTitle,
                      message: PaymentsCopy.errorBody(state.error?.code ?? ''),
                      onRetry: () => unawaited(
                        context.read<PaymentRequestsCubit>().retry(),
                      ),
                    ),
                  ),
                  RequestsPhase.loaded when selected != null => RequestDetail(
                    key: ValueKey(selected.orderId),
                    request: selected,
                    canRefund: canRefund,
                  ),
                  RequestsPhase.loaded => SingleChildScrollView(
                    child: EmptyState(
                      title: SalesCopy.notListedTitle,
                      message: SalesCopy.notListedBody,
                      actionLabel: SalesCopy.backToRequests,
                      onAction: () => context.go(back),
                    ),
                  ),
                },
              ),
            ],
          );
        },
      );
}
