import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_page.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The InstaPay and wallet details students see at checkout. Needs a
/// [TransferDetailsCubit] above it.
class TransferDetailsCard extends StatelessWidget {
  const TransferDetailsCard({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<TransferDetailsCubit, TransferDetailsState>(
        buildWhen: (a, b) =>
            a.phase != b.phase ||
            a.revision != b.revision ||
            a.error != b.error,
        builder: (context, state) => SalesCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s4,
            children: [
              Text(
                SalesCopy.transferTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              switch (state.phase) {
                TransferPhase.loading => const AppSkeleton(),
                TransferPhase.error => ErrorRetry(
                  title: SalesCopy.transferLoadErrorTitle,
                  message: PaymentsCopy.errorBody(state.error?.code ?? ''),
                  onRetry: () =>
                      unawaited(context.read<TransferDetailsCubit>().load()),
                ),
                TransferPhase.loaded => _Form(revision: state.revision),
              },
            ],
          ),
        ),
      );
}

class _Form extends StatelessWidget {
  const _Form({required this.revision});

  final int revision;

  // Fields are rebuilt from the draft only when the revision changes
  // (load, discard), so typing never fights the controller.
  Widget _field(TransferDetails initial, TransferField field, String label) =>
      _TransferTextField(
        key: ValueKey('transfer-${field.name}-$revision'),
        field: field,
        label: label,
        initial: initial.valueOf(field),
      );

  @override
  Widget build(BuildContext context) {
    final initial = context.read<TransferDetailsCubit>().state.draft;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s3,
      children: [
        Text(SalesCopy.transferNote, style: theme.textTheme.bodyMedium),
        Text(SalesCopy.instapayHeading, style: theme.textTheme.titleSmall),
        _field(initial, TransferField.instapayIpa, SalesCopy.ipaLabel),
        _field(
          initial,
          TransferField.instapayReceiverName,
          SalesCopy.receiverNameLabel,
        ),
        Text(SalesCopy.walletHeading, style: theme.textTheme.titleSmall),
        _field(
          initial,
          TransferField.walletNumber,
          SalesCopy.walletNumberLabel,
        ),
        _field(
          initial,
          TransferField.walletProvider,
          SalesCopy.walletProviderLabel,
        ),
        _field(
          initial,
          TransferField.walletReceiverName,
          SalesCopy.receiverNameLabel,
        ),
        const _SaveBar(),
      ],
    );
  }
}

class _TransferTextField extends StatefulWidget {
  const _TransferTextField({
    required this.field,
    required this.label,
    required this.initial,
    super.key,
  });

  final TransferField field;
  final String label;
  final String initial;

  @override
  State<_TransferTextField> createState() => _TransferTextFieldState();
}

class _TransferTextFieldState extends State<_TransferTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocSelector<TransferDetailsCubit, TransferDetailsState, bool>(
        selector: (state) => !state.saving,
        builder: (context, enabled) => TextField(
          key: Key('transfer-field-${widget.field.name}'),
          controller: _controller,
          enabled: enabled,
          textDirection: TextDirection.ltr,
          maxLength: SalesCopy.transferFieldMaxLength,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          onChanged: (text) =>
              context.read<TransferDetailsCubit>().edit(widget.field, text),
          decoration: InputDecoration(labelText: widget.label),
        ),
      );
}

class _SaveBar extends StatelessWidget {
  const _SaveBar();

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<TransferDetailsCubit, TransferDetailsState>(
        buildWhen: (a, b) =>
            a.isDirty != b.isDirty ||
            a.canSave != b.canSave ||
            a.saving != b.saving ||
            a.saveError != b.saveError,
        builder: (context, state) {
          final cubit = context.read<TransferDetailsCubit>();
          final error = state.saveError;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s3,
            children: [
              if (error != null)
                AppBanner(
                  message: SalesCopy.transferError(error.code),
                  kind: AppBannerKind.error,
                ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpace.s2,
                runSpacing: AppSpace.s2,
                children: [
                  TextButton(
                    onPressed: state.isDirty && !state.saving
                        ? cubit.discard
                        : null,
                    child: const Text(SalesCopy.discard),
                  ),
                  LoadingButton(
                    key: const Key('transfer-save'),
                    label: SalesCopy.saveDetails,
                    isLoading: state.saving,
                    onPressed: state.canSave
                        ? () => unawaited(cubit.save())
                        : null,
                  ),
                ],
              ),
            ],
          );
        },
      );
}
