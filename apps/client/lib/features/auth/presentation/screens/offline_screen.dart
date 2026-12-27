import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

/// Shown when the app opens with a stored session but cannot register the
/// device: no connection, or the server failed.
class OfflineScreen extends StatelessWidget {
  const OfflineScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.appColors.background,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.s4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.authCard),
            child: BlocSelector<AuthCubit, AuthState, bool>(
              selector: (state) =>
                  state is AuthBusy || state is AuthOffline && state.retrying,
              builder: (context, retrying) => ErrorRetry(
                title: "Couldn't connect.",
                message:
                    "You're still signed in. "
                    'Check your connection and try again.',
                isRetrying: retrying,
                onRetry: () => unawaited(context.read<AuthCubit>().start()),
                secondaryLabel: 'Sign out',
                onSecondary: () =>
                    unawaited(context.read<AuthCubit>().signOut()),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
