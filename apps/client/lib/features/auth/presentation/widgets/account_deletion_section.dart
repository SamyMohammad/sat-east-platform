import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/format_date.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/auth_copy.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_state.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// "Delete account" on My account (A5, students only). Provides its own
/// cubit; use [AccountDeletionView] with a provided cubit in tests.
class AccountDeletionSection extends StatelessWidget {
  const AccountDeletionSection({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) {
      final cubit = getIt<AccountDeletionCubit>();
      unawaited(cubit.load());
      return cubit;
    },
    child: const AccountDeletionView(),
  );
}

class AccountDeletionView extends StatelessWidget {
  const AccountDeletionView({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s3,
    children: [
      Text(
        AccountDeletionCopy.title,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      BlocBuilder<AccountDeletionCubit, AccountDeletionState>(
        builder: (context, state) => switch (state) {
          AccountDeletionLoading() => const Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox.square(
              dimension: AppSize.touchTarget,
              child: Padding(
                padding: EdgeInsets.all(AppSpace.s3),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          AccountDeletionLoadError(:final error) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s3,
            children: [
              AppBanner(
                message: AccountDeletionCopy.error(error.code),
                kind: AppBannerKind.error,
              ),
              LoadingButton(
                label: 'Try again',
                variant: AppButtonVariant.secondary,
                onPressed: () =>
                    unawaited(context.read<AccountDeletionCubit>().load()),
              ),
            ],
          ),
          AccountDeletionLoaded(:final scheduledFor?) => _Scheduled(
            scheduledFor: scheduledFor,
            state: state,
          ),
          AccountDeletionLoaded() => _RequestForm(state: state),
        },
      ),
    ],
  );
}

class _Scheduled extends StatelessWidget {
  const _Scheduled({required this.scheduledFor, required this.state});

  final DateTime scheduledFor;
  final AccountDeletionLoaded state;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s3,
    children: [
      AppBanner(
        message: AccountDeletionCopy.scheduled(scheduledFor),
        kind: AppBannerKind.warning,
      ),
      if (state.error case final error?)
        AppBanner(
          message: AccountDeletionCopy.error(error.code),
          kind: AppBannerKind.error,
        ),
      LoadingButton(
        label: AccountDeletionCopy.cancel,
        variant: AppButtonVariant.secondary,
        isLoading: state.busy,
        onPressed: state.busy
            ? null
            : () => unawaited(context.read<AccountDeletionCubit>().cancel()),
      ),
    ],
  );
}

class _RequestForm extends StatefulWidget {
  const _RequestForm({required this.state});

  final AccountDeletionLoaded state;

  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.state.busy || _password.text.isEmpty) return;
    unawaited(context.read<AccountDeletionCubit>().request(_password.text));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s3,
    children: [
      Text(AccountDeletionCopy.explain(widget.state.graceDays)),
      if (widget.state.error case final error?)
        AppBanner(
          message: AccountDeletionCopy.error(error.code),
          kind: AppBannerKind.error,
        ),
      AuthTextField(
        label: 'Current password',
        controller: _password,
        isPassword: true,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.password],
        onSubmitted: (_) => _submit(),
      ),
      ListenableBuilder(
        listenable: _password,
        builder: (context, _) => LoadingButton(
          label: AccountDeletionCopy.request,
          variant: AppButtonVariant.destructive,
          isLoading: widget.state.busy,
          onPressed: widget.state.busy || _password.text.isEmpty
              ? null
              : _submit,
        ),
      ),
    ],
  );
}

/// English copy for account deletion (rule 8).
abstract final class AccountDeletionCopy {
  static const title = 'Delete account';
  static String explain(int days) =>
      'Your account will be deleted $days days after you ask. Until then '
      'you can keep using it and cancel at any time. Deleting removes your '
      'profile, progress, scores and devices. Payment records stay for '
      'accounting without your name or email. This cannot be undone once it '
      'happens.';
  static const request = 'Delete my account';
  static const cancel = 'Cancel deletion';

  static String scheduled(DateTime when) =>
      'Your account will be deleted on ${formatLongDate(when)}. '
      'Cancel before then to keep it.';

  static String error(String code) => switch (code) {
    ErrorCodes.wrongPassword => "That password isn't right. Try again.",
    ErrorCodes.accountHasOpenPayment =>
      'A payment of yours is still being reviewed. Try again once it is '
          'approved or rejected.',
    _ => authErrorCopy(code),
  };
}
