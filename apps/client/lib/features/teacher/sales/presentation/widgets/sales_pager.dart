import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';

/// "21-40 of 55" with previous and next buttons. A null callback disables its
/// button.
class SalesPager extends StatelessWidget {
  const SalesPager({
    required this.start,
    required this.end,
    required this.total,
    required this.onPrevious,
    required this.onNext,
    super.key,
  });

  final int start;
  final int end;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(SalesCopy.pageRange(start, end, total), style: AppType.count),
      IconButton(
        tooltip: SalesCopy.previousPage,
        onPressed: onPrevious,
        icon: const Icon(AppIcons.previous),
      ),
      IconButton(
        tooltip: SalesCopy.nextPage,
        onPressed: onNext,
        icon: const Icon(AppIcons.next),
      ),
    ],
  );
}
