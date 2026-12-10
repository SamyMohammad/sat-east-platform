import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_request.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/shared/widgets/app_chip.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

/// Status filters in display order. `null` is "All"; `cancelled` is never
/// offered because the RPC rejects it.
const List<OrderStatus?> requestFilters = [
  OrderStatus.underReview,
  OrderStatus.awaitingPayment,
  OrderStatus.approved,
  OrderStatus.rejected,
  OrderStatus.expired,
  OrderStatus.refunded,
  null,
];

String requestFilterLabel(OrderStatus? status) => status == null
    ? SalesCopy.filterAll
    : PaymentsCopy.orderStatusLabel(status);

/// Filter chips, the paged rows and the pager. [onOpen] runs when a row is
/// tapped.
class RequestList extends StatelessWidget {
  const RequestList({required this.onOpen, super.key});

  final ValueChanged<PaymentRequest> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Padding(
        padding: EdgeInsets.all(AppSpace.s4),
        child: _FilterBar(),
      ),
      Expanded(
        child: BlocBuilder<PaymentRequestsCubit, PaymentRequestsState>(
          builder: (context, state) => switch (state.phase) {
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
            RequestsPhase.loaded => _Loaded(
              page: state.data!,
              selectedId: state.selectedId,
              onOpen: onOpen,
            ),
          },
        ),
      ),
    ],
  );
}

class _FilterBar extends StatelessWidget {
  const _FilterBar();

  @override
  Widget build(BuildContext context) =>
      BlocSelector<PaymentRequestsCubit, PaymentRequestsState, OrderStatus?>(
        selector: (state) => state.status,
        builder: (context, current) => Semantics(
          label: SalesCopy.filterLabel,
          child: Wrap(
            spacing: AppSpace.s2,
            runSpacing: AppSpace.s2,
            children: [
              for (final status in requestFilters)
                AppChip(
                  key: ValueKey('filter-${status?.wireName ?? 'all'}'),
                  kind: AppChipKind.filter,
                  label: requestFilterLabel(status),
                  selected: status == current,
                  onSelected: (_) => unawaited(
                    context.read<PaymentRequestsCubit>().setStatus(status),
                  ),
                ),
            ],
          ),
        ),
      );
}

class _Loaded extends StatelessWidget {
  const _Loaded({
    required this.page,
    required this.selectedId,
    required this.onOpen,
  });

  final PaymentRequestsPage page;
  final String? selectedId;
  final ValueChanged<PaymentRequest> onOpen;

  @override
  Widget build(BuildContext context) {
    if (page.rows.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          title: SalesCopy.emptyTitle,
          message: SalesCopy.emptyBody,
        ),
      );
    }
    final cubit = context.read<PaymentRequestsCubit>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s4,
        0,
        AppSpace.s4,
        AppSpace.s4,
      ),
      children: [
        for (final row in page.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s3),
            child: _RequestRow(
              request: row,
              selected: row.orderId == selectedId,
              onTap: () => onOpen(row),
            ),
          ),
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              SalesCopy.pageRange(page.start, page.end, page.total),
              style: AppType.count,
            ),
            IconButton(
              tooltip: SalesCopy.previousPage,
              onPressed: page.hasPrevious
                  ? () => unawaited(cubit.previousPage())
                  : null,
              icon: const Icon(AppIcons.previous),
            ),
            IconButton(
              tooltip: SalesCopy.nextPage,
              onPressed: page.hasNext
                  ? () => unawaited(cubit.nextPage())
                  : null,
              icon: const Icon(AppIcons.next),
            ),
          ],
        ),
      ],
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.request,
    required this.selected,
    required this.onTap,
  });

  final PaymentRequest request;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final method = request.method;
    final details = [
      formatPrice(
        Price(currency: request.currency, amountMinor: request.amountMinor),
      ),
      if (method != null) PaymentsCopy.methodName(method),
      MaterialLocalizations.of(context).formatMediumDate(
        request.createdAt.toLocal(),
      ),
    ].join(' \u00b7 ');
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? colors.brandWash : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: selected ? colors.brandLine : colors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpace.s1,
                    children: [
                      Text(
                        request.studentLabel,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (request.studentLabel != request.studentEmail)
                        Text(
                          request.studentEmail,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.inkSecondary,
                          ),
                        ),
                      Text(
                        request.courseTitle,
                        style: theme.textTheme.bodyLarge,
                      ),
                      Text(details, style: theme.textTheme.bodyMedium),
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.s1),
                        child: AppChip(
                          label: PaymentsCopy.orderStatusLabel(request.status),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(AppIcons.next),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
