import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';

/// Hairline ledger: answers and accuracy over the recent window. With no
/// answers it shows a quiet dash, never a made-up number.
class HomeLedger extends StatelessWidget {
  const HomeLedger({required this.recent, required this.wide, super.key});
  final HomeRecentStats recent;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final empty = recent.answers <= 0;
    final accuracy = recent.accuracyPct;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _Cell(
              label: HomeCopy.answered(recent.windowDays),
              value: empty ? HomeCopy.noValue : '${recent.answers}',
              note: empty ? HomeCopy.noAnswers(recent.windowDays) : null,
              wide: wide,
            ),
          ),
          Expanded(
            child: _Cell(
              label: HomeCopy.accuracy(recent.windowDays),
              value: accuracy == null ? HomeCopy.noValue : '$accuracy%',
              wide: wide,
              divider: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.value,
    required this.wide,
    this.note,
    this.divider = false,
  });
  final String label;
  final String value;
  final String? note;
  final bool wide;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: divider
              ? Border(
                  left: BorderSide(color: colors.line),
                )
              : null,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? AppSpace.s8 + AppSpace.s2 : AppSpace.s4,
            vertical: wide ? AppSpace.s8 : AppSpace.s5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s2,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.inkSecondary,
                ),
              ),
              Text(
                value,
                style: AppType.numeralSmall.copyWith(color: colors.ink),
              ),
              if (note != null)
                Text(
                  note!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
