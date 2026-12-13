import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:sat_east_client/features/payments/presentation/payments_copy.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/assistant.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/assistants_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/assistants_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/sales_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/sales_page.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/empty_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// The Assistants tab (ADM-08): who may review payment requests.
class AssistantsTab extends StatelessWidget {
  const AssistantsTab({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider<AssistantsCubit>(
    create: (_) {
      final cubit = getIt<AssistantsCubit>();
      unawaited(cubit.load());
      return cubit;
    },
    child: BlocListener<AssistantsCubit, AssistantsState>(
      listenWhen: (a, b) => a.outcome != b.outcome && b.outcome != null,
      listener: (context, state) {
        final outcome = state.outcome!;
        showSalesMessage(
          context,
          switch (outcome.kind) {
            AssistantOutcomeKind.added => SalesCopy.assistantAdded,
            AssistantOutcomeKind.removed => SalesCopy.assistantRemoved,
            AssistantOutcomeKind.removeFailed => PaymentsCopy.errorBody(
              outcome.error?.code ?? '',
            ),
          },
        );
      },
      child: const _AssistantsView(),
    ),
  );
}

class _AssistantsView extends StatelessWidget {
  const _AssistantsView();

  @override
  Widget build(BuildContext context) => SalesPage(
    children: [
      Text(
        SalesCopy.assistantsExplain,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const _AddForm(),
      BlocBuilder<AssistantsCubit, AssistantsState>(
        buildWhen: (a, b) =>
            a.phase != b.phase ||
            a.assistants != b.assistants ||
            a.removingId != b.removingId ||
            a.adding != b.adding,
        builder: (context, state) => switch (state.phase) {
          AssistantsPhase.loading => const AppSkeleton(),
          AssistantsPhase.error => ErrorRetry(
            title: SalesCopy.assistantsLoadErrorTitle,
            message: PaymentsCopy.errorBody(state.error?.code ?? ''),
            onRetry: () => unawaited(context.read<AssistantsCubit>().load()),
          ),
          AssistantsPhase.loaded when state.assistants.isEmpty =>
            const EmptyState(
              title: SalesCopy.assistantsEmptyTitle,
              message: SalesCopy.assistantsEmptyBody,
              icon: AppIcons.profile,
            ),
          AssistantsPhase.loaded => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s3,
            children: [
              for (final assistant in state.assistants)
                _AssistantCard(
                  key: ValueKey(assistant.userId),
                  assistant: assistant,
                  removing: state.removingId == assistant.userId,
                  enabled: !state.busy,
                ),
            ],
          ),
        },
      ),
    ],
  );
}

class _AddForm extends StatefulWidget {
  const _AddForm();

  @override
  State<_AddForm> createState() => _AddFormState();
}

class _AddFormState extends State<_AddForm> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final added = await context.read<AssistantsCubit>().add(_controller.text);
    if (added && mounted) _controller.clear();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<AssistantsCubit, AssistantsState>(
        buildWhen: (a, b) =>
            a.adding != b.adding ||
            a.addError != b.addError ||
            a.phase != b.phase ||
            a.removingId != b.removingId,
        builder: (context, state) {
          final error = state.addError;
          return SalesCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.s3,
              children: [
                AuthTextField(
                  key: const Key('assistant-email'),
                  label: SalesCopy.assistantEmailLabel,
                  controller: _controller,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => unawaited(_add()),
                  error: error == null
                      ? null
                      : Text(SalesCopy.addAssistantError(error.code)),
                ),
                LoadingButton(
                  key: const Key('assistant-add'),
                  label: SalesCopy.addAssistant,
                  icon: AppIcons.add,
                  isLoading: state.adding,
                  onPressed:
                      state.phase == AssistantsPhase.loaded && !state.busy
                      ? () => unawaited(_add())
                      : null,
                ),
              ],
            ),
          );
        },
      );
}

class _AssistantCard extends StatelessWidget {
  const _AssistantCard({
    required this.assistant,
    required this.removing,
    required this.enabled,
    super.key,
  });

  final Assistant assistant;
  final bool removing;
  final bool enabled;

  Future<void> _confirmRemove(BuildContext context) async {
    final cubit = context.read<AssistantsCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        title: SalesCopy.removeAssistantTitle,
        content: Text(SalesCopy.removeAssistantBody(assistant.label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text(SalesCopy.cancel),
          ),
          LoadingButton(
            key: const Key('assistant-remove-confirm'),
            label: SalesCopy.removeAssistant,
            variant: AppButtonVariant.destructive,
            onPressed: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    );
    if (confirmed ?? false) unawaited(cubit.remove(assistant));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final since = assistant.since;
    return SalesCard(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.s3,
        runSpacing: AppSpace.s3,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.s1,
              children: [
                if (assistant.name.isNotEmpty)
                  Text(assistant.name, style: theme.textTheme.titleMedium),
                Text(
                  assistant.email,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.bodyMedium,
                ),
                if (since != null)
                  Text(
                    SalesCopy.assistantSince(
                      MaterialLocalizations.of(
                        context,
                      ).formatShortDate(since.toLocal()),
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          LoadingButton(
            key: Key('assistant-remove-${assistant.userId}'),
            label: SalesCopy.removeAssistant,
            variant: AppButtonVariant.secondary,
            isLoading: removing,
            onPressed: enabled
                ? () => unawaited(_confirmRemove(context))
                : null,
          ),
        ],
      ),
    );
  }
}
