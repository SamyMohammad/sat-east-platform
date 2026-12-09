import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/catalogue/domain/entities/price.dart';
import 'package:sat_east_client/features/catalogue/presentation/price_format.dart';
import 'package:sat_east_client/features/catalogue/presentation/widgets/catalogue_frame.dart';
import 'package:sat_east_client/features/payments/domain/entities/order.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_state.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/order_tile.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key, this.create});

  /// Builds the cubit; defaults to the `get_it` factory. Tests inject one.
  final OrdersCubit Function()? create;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) {
      final cubit = create?.call() ?? getIt<OrdersCubit>();
      unawaited(cubit.load());
      return cubit;
    },
    child: OrdersView(
      onOpenCourse: (slug) => context.go(AppRoutes.coursePurchase(slug)),
    ),
  );
}

class OrdersView extends StatelessWidget {
  const OrdersView({required this.onOpenCourse, super.key});

  /// Called with the course slug of a tapped order.
  final ValueChanged<String> onOpenCourse;

  @override
  Widget build(BuildContext context) => CatalogueFrame(
    fallbackLocation: AppRoutes.profile,
    showTitle: false,
    child: BlocBuilder<OrdersCubit, OrdersState>(
      builder: (context, state) => switch (state) {
        OrdersLoading() => const Padding(
          padding: EdgeInsets.all(AppSpace.s6),
          child: AppSkeleton(),
        ),
        OrdersFailed(:final error) => ErrorRetry(
          title: PaymentsCopy.ordersLoadErrorTitle,
          message: PaymentsCopy.errorBody(error.code),
          onRetry: () => unawaited(context.read<OrdersCubit>().load()),
        ),
        OrdersEmpty() => const EmptyState(
          icon: AppIcons.courses,
          title: PaymentsCopy.ordersEmptyTitle,
          message: PaymentsCopy.ordersEmptyBody,
        ),
        OrdersLoaded(:final orders) => _List(
          orders: orders,
          onOpenCourse: onOpenCourse,
        ),
      },
    ),
  );
}

class _List extends StatelessWidget {
  const _List({required this.orders, required this.onOpenCourse});

  final List<Order> orders;
  final ValueChanged<String> onOpenCourse;

  @override
  Widget build(BuildContext context) => ListView.separated(
    padding: const EdgeInsets.all(AppSpace.s6),
    itemCount: orders.length + 1,
    separatorBuilder: (_, _) => const SizedBox(height: AppSpace.s3),
    itemBuilder: (context, index) {
      if (index == 0) {
        return Semantics(
          header: true,
          child: Text(
            PaymentsCopy.ordersTitle,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        );
      }
      final order = orders[index - 1];
      final slug = order.courseSlug;
      return OrderTile(
        order: order,
        amount: formatPrice(
          Price(currency: order.currency, amountMinor: order.amountMinor),
        ),
        onTap: slug == null ? null : () => onOpenCourse(slug),
      );
    },
  );
}
