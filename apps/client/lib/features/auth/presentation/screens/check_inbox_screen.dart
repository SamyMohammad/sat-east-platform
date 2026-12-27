import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_card.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/captcha_slot.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/resend_confirmation.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/app_status_frame.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

class CheckInboxScreen extends StatefulWidget {
  const CheckInboxScreen({super.key, this.accessApp});

  /// Off the web the email link opens a browser, not this app (null follows
  /// [Env.isAccessApp]).
  final bool? accessApp;

  @override
  State<CheckInboxScreen> createState() => _CheckInboxScreenState();
}

class _CheckInboxScreenState extends State<CheckInboxScreen> {
  final _captcha = CaptchaController();
  final Captcha _provider = getIt<Captcha>();

  @override
  void dispose() {
    _captcha.dispose();
    super.dispose();
  }

  String _confirmation(String email) => widget.accessApp ?? Env.isAccessApp
      ? 'We sent a confirmation link to $email. Open the link in your browser '
            'to confirm your email. Then come back to this app and sign in.'
      : 'We sent a confirmation link to $email. Open it, then sign in.';

  @override
  Widget build(BuildContext context) =>
      BlocSelector<AuthCubit, AuthState, (String, bool)>(
        selector: (state) => (
          state is AuthConfirmationSent ? state.email : '',
          state is AuthResetLinkSent,
        ),
        builder: (context, info) {
          final (email, reset) = info;
          return AuthCard(
            // Pinned, so the security check is fully on screen.
            footer: email.isEmpty
                ? null
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpace.s2,
                    children: [
                      CaptchaSlot(captcha: _provider, controller: _captcha),
                      ResendConfirmation(
                        email: () => email,
                        provider: _provider,
                        controller: _captcha,
                      ),
                    ],
                  ),
            children: [
              AppStatusFrame(
                icon: AppIcons.inbox,
                illustration: AppIllustrationName.inbox,
                title: 'Check your inbox',
                message: reset
                    ? 'If an account exists for that email, we sent a reset '
                          'link.'
                    : _confirmation(email),
                actions: [
                  LoadingButton(
                    label: 'Back to sign in',
                    onPressed: context
                        .read<AuthCubit>()
                        .acknowledgeConfirmation,
                  ),
                ],
              ),
            ],
          );
        },
      );
}
