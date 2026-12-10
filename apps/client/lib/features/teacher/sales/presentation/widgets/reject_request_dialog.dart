import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Asks for the rejection reason. Pops the trimmed reason (1-500
/// characters), or null when cancelled.
class RejectRequestDialog extends StatefulWidget {
  const RejectRequestDialog({super.key});

  @override
  State<RejectRequestDialog> createState() => _RejectRequestDialogState();
}

class _RejectRequestDialogState extends State<RejectRequestDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: SalesCopy.rejectTitle,
    content: TextField(
      controller: _controller,
      autofocus: true,
      minLines: 3,
      maxLines: 5,
      maxLength: SalesCopy.reasonMaxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      textCapitalization: TextCapitalization.sentences,
      textDirection: TextDirection.ltr,
      decoration: const InputDecoration(
        labelText: SalesCopy.reasonLabel,
        hintText: SalesCopy.reasonHint,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(SalesCopy.cancel),
      ),
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: _controller,
        builder: (context, value, _) {
          final reason = value.text.trim();
          return LoadingButton(
            label: SalesCopy.reject,
            variant: AppButtonVariant.destructive,
            onPressed: reason.isEmpty
                ? null
                : () => Navigator.of(context).pop(reason),
          );
        },
      ),
    ],
  );
}
