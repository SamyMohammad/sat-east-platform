import 'package:flutter/material.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/payments/presentation/widgets/checkout_card.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Reference, sender and receipt image. The image lives in the cubit
/// ([image]); the text fields are local and survive state changes.
class ProofForm extends StatefulWidget {
  const ProofForm({
    required this.image,
    required this.isSubmitting,
    required this.onPick,
    required this.onSubmit,
    super.key,
    this.errorText,
  });

  final PickedImage? image;
  final bool isSubmitting;
  final VoidCallback onPick;
  final void Function(String reference, String sender) onSubmit;
  final String? errorText;

  @override
  State<ProofForm> createState() => _ProofFormState();
}

class _ProofFormState extends State<ProofForm> {
  final _reference = TextEditingController();
  final _sender = TextEditingController();

  @override
  void dispose() {
    _reference.dispose();
    _sender.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = widget.image;
    return CheckoutCard(
      title: PaymentsCopy.proofTitle,
      children: [
        AuthTextField(
          label: PaymentsCopy.referenceLabel,
          controller: _reference,
          textInputAction: TextInputAction.next,
        ),
        Text(
          PaymentsCopy.referenceHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.appColors.inkSecondary,
          ),
        ),
        AuthTextField(
          label: PaymentsCopy.senderLabel,
          controller: _sender,
          textInputAction: TextInputAction.done,
        ),
        Text(
          PaymentsCopy.senderHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.appColors.inkSecondary,
          ),
        ),
        Row(
          spacing: AppSpace.s2,
          children: [
            Icon(
              image == null ? AppIcons.upload : AppIcons.correct,
              size: AppSize.iconSmall,
              color: context.appColors.inkSecondary,
            ),
            Expanded(
              child: Text(
                image == null
                    ? PaymentsCopy.noImage
                    : '${image.name} (${_formatSize(image.size)})',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        LoadingButton(
          label: image == null
              ? PaymentsCopy.pickImage
              : PaymentsCopy.changeImage,
          variant: AppButtonVariant.secondary,
          expanded: true,
          onPressed: widget.isSubmitting ? null : widget.onPick,
        ),
        LoadingButton(
          label: PaymentsCopy.submitProof,
          expanded: true,
          isLoading: widget.isSubmitting,
          errorText: widget.errorText,
          onPressed: () => widget.onSubmit(_reference.text, _sender.text),
        ),
      ],
    );
  }
}

String _formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
