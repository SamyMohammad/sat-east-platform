import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// A labelled value, optionally with a copy button. Copying switches the
/// button to "Copied"; there is no timer, so it stays until the row is rebuilt
/// with a new value.
class CopyRow extends StatefulWidget {
  const CopyRow({
    required this.label,
    required this.value,
    super.key,
    this.copyable = true,
  });

  final String label;
  final String value;
  final bool copyable;

  @override
  State<CopyRow> createState() => _CopyRowState();
}

class _CopyRowState extends State<CopyRow> {
  bool _copied = false;

  @override
  void didUpdateWidget(CopyRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _copied = false;
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      spacing: AppSpace.s3,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.s1,
            children: [
              Text(
                widget.label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: context.appColors.inkSecondary,
                ),
              ),
              SelectableText(widget.value, style: theme.textTheme.titleMedium),
            ],
          ),
        ),
        if (widget.copyable)
          Semantics(
            label: 'Copy ${widget.label}',
            child: LoadingButton(
              label: _copied ? PaymentsCopy.copied : PaymentsCopy.copy,
              icon: _copied ? AppIcons.stepDone : AppIcons.copy,
              variant: AppButtonVariant.tertiary,
              onPressed: () => unawaited(_copy()),
            ),
          ),
      ],
    );
  }
}
