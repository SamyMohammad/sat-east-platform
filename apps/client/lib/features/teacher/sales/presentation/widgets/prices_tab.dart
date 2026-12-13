import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/course_prices_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/course_prices_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/course_price_card.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_page.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/transfer_details_card.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

/// The Prices tab (ADM-05): one price card per course, then the transfer
/// details students pay to.
class PricesTab extends StatelessWidget {
  const PricesTab({super.key});

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider<CoursePricesCubit>(
        create: (_) {
          final cubit = getIt<CoursePricesCubit>();
          unawaited(cubit.load());
          return cubit;
        },
      ),
      BlocProvider<TransferDetailsCubit>(
        create: (_) {
          final cubit = getIt<TransferDetailsCubit>();
          unawaited(cubit.load());
          return cubit;
        },
      ),
    ],
    child: MultiBlocListener(
      listeners: [
        BlocListener<CoursePricesCubit, CoursePricesState>(
          listenWhen: (a, b) => a.savedCount != b.savedCount,
          listener: (context, _) =>
              showSalesMessage(context, SalesCopy.priceSaved),
        ),
        BlocListener<TransferDetailsCubit, TransferDetailsState>(
          listenWhen: (a, b) => a.savedCount != b.savedCount,
          listener: (context, _) =>
              showSalesMessage(context, SalesCopy.transferSaved),
        ),
      ],
      child: const _PricesView(),
    ),
  );
}

class _PricesView extends StatelessWidget {
  const _PricesView();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SalesPage(
      children: [
        Text(SalesCopy.pricesTitle, style: theme.textTheme.titleLarge),
        Text(SalesCopy.pricesNote, style: theme.textTheme.bodyMedium),
        BlocBuilder<CoursePricesCubit, CoursePricesState>(
          builder: (context, state) => switch (state.phase) {
            PricesPhase.loading => const AppSkeleton(),
            PricesPhase.error => ErrorRetry(
              title: SalesCopy.pricesLoadErrorTitle,
              message: PaymentsCopy.errorBody(state.error?.code ?? ''),
              onRetry: () =>
                  unawaited(context.read<CoursePricesCubit>().load()),
            ),
            PricesPhase.loaded when state.prices.isEmpty => const EmptyState(
              title: SalesCopy.pricesEmptyTitle,
              message: SalesCopy.pricesEmptyBody,
            ),
            PricesPhase.loaded => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.s3,
              children: [
                for (final price in state.prices)
                  CoursePriceCard(
                    key: ValueKey(price.courseId),
                    price: price,
                    row: state.rowOf(price.courseId),
                    onSave: (text) => unawaited(
                      context.read<CoursePricesCubit>().savePrice(
                        price.courseId,
                        text,
                      ),
                    ),
                  ),
              ],
            ),
          },
        ),
        const TransferDetailsCard(),
      ],
    );
  }
}
