import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';

/// The Sales tabs, each its own route so they stay deep-linkable (S3-1).
const List<(String, String)> salesTabs = [
  (SalesCopy.tabRequests, AppRoutes.teacherSalesRequests),
  (SalesCopy.tabCoupons, AppRoutes.teacherSalesCoupons),
  (SalesCopy.tabCodes, AppRoutes.teacherSalesCodes),
  (SalesCopy.tabPrices, AppRoutes.teacherSalesPrices),
  (SalesCopy.tabAssistants, AppRoutes.teacherSalesAssistants),
];

/// The tab a sales [path] belongs to; unknown paths fall back to Requests.
int salesTabIndex(String path) {
  for (var i = 1; i < salesTabs.length; i++) {
    final base = salesTabs[i].$2;
    if (path == base || path.startsWith('$base/')) return i;
  }
  return 0;
}

/// Header and route-driven tabs around one Sales tab body ([child]).
/// An [assistant] sees Requests only, so no tab bar (S3-2).
class SalesScreen extends StatefulWidget {
  const SalesScreen({required this.child, this.assistant = false, super.key});

  final Widget child;
  final bool assistant;

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _controller = TabController(
    length: salesTabs.length,
    vsync: this,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final index = salesTabIndex(GoRouterState.of(context).uri.path);
    if (_controller.index != index) _controller.index = index;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.s6,
          AppSpace.s6,
          AppSpace.s6,
          AppSpace.s2,
        ),
        child: Text(
          SalesCopy.title,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      ),
      if (!widget.assistant)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TabBar(
            controller: _controller,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final tab in salesTabs) Tab(text: tab.$1)],
            onTap: (index) => context.go(salesTabs[index].$2),
          ),
        ),
      Expanded(child: widget.child),
    ],
  );
}
