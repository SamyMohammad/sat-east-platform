import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/format_date.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/auth_copy.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_state.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_overlays.dart';
import 'package:sat_east_client/shared/widgets/dialog_error_notice.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// "Delete account" on My account (A5, students only), collapsed behind a
/// button that opens the dialog. The [AccountDeletionCubit] comes from above.
class AccountDeletionView extends StatelessWidget {
  const AccountDeletionView({super.key, this.now, this.hideScheduled = false});

  /// Injected clock for the date the dialog shows.
  final DateTime Function()? now;

  /// Set when [AccountDeletionNotice] already shows the scheduled deletion.
  final bool hideScheduled;

  @override
  Widget build(BuildContext context) =>
      BlocSelector<AccountDeletionCubit, AccountDeletionState, bool>(
        selector: (state) =>
            hideScheduled &&
            state is AccountDeletionLoaded &&
            state.isScheduled,
        builder: (context, hidden) =>
            hidden ? const SizedBox.shrink() : _section(context),
      );

  Widget _section(BuildContext context) => Column(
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
          AccountDeletionLoaded() => Align(
            alignment: AlignmentDirectional.centerStart,
            child: LoadingButton(
              label: AccountDeletionCopy.open,
              variant: AppButtonVariant.secondary,
              onPressed: () => unawaited(_openDialog(context, state.graceDays)),
            ),
          ),
        },
      ),
    ],
  );

  Future<void> _openDialog(BuildContext context, int graceDays) {
    final cubit = context.read<AccountDeletionCubit>()..dismissError();
    final date = (now ?? DateTime.now)().add(Duration(days: graceDays));
    return showAppDialog<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _DeleteDialog(date: date, graceDays: graceDays),
      ),
    );
  }
}

/// The warning at the top of Profile while a deletion is scheduled.
class AccountDeletionNotice extends StatelessWidget {
  const AccountDeletionNotice({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<AccountDeletionCubit, AccountDeletionState>(
        builder: (context, state) => switch (state) {
          AccountDeletionLoaded(:final scheduledFor?) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s5),
            child: _Scheduled(scheduledFor: scheduledFor, state: state),
          ),
          _ => const SizedBox.shrink(),
        },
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

/// Date, consequences, password and the destructive button. Enter in the
/// password field does not submit.
class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.date, required this.graceDays});

  final DateTime date;
  final int graceDays;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<AccountDeletionCubit, AccountDeletionState>(
        listenWhen: (_, next) =>
            next is AccountDeletionLoaded && next.isScheduled ||
            next is AccountDeletionLoadError,
        listener: (context, _) => Navigator.of(context).pop(),
        builder: (context, state) {
          final loaded = state is AccountDeletionLoaded ? state : null;
          final busy = loaded?.busy ?? false;
          // Leaving mid-request would look like cancelling it.
          return PopScope(
            canPop: !busy,
            child: AppDialog(
              title: AccountDeletionCopy.dialogTitle,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.s3,
                children: [
                  Text(AccountDeletionCopy.date(widget.date)),
                  Text(AccountDeletionCopy.explain(widget.graceDays)),
                  if (loaded?.error case final error?)
                    DialogErrorNotice(
                      message: AccountDeletionCopy.error(error.code),
                    ),
                  AuthTextField(
                    label: 'Current password',
                    controller: _password,
                    isPassword: true,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                  ),
                ],
              ),
              actions: [
                LoadingButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.tertiary,
                  onPressed: busy ? null : () => Navigator.of(context).pop(),
                ),
                ListenableBuilder(
                  listenable: _password,
                  builder: (context, _) => LoadingButton(
                    label: AccountDeletionCopy.request,
                    variant: AppButtonVariant.destructive,
                    isLoading: busy,
                    onPressed: busy || _password.text.isEmpty
                        ? null
                        : () => unawaited(
                            context.read<AccountDeletionCubit>().request(
                              _password.text,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

/// English copy for account deletion (rule 8).
abstract final class AccountDeletionCopy {
  static const title = 'Delete account';
  static const open = 'Delete account…';
  static const dialogTitle = 'Delete your account?';
  static String date(DateTime when) =>
      'If you ask today, it will be deleted on ${formatLongDate(when)}.';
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
