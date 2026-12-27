import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/auth_copy.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// 'Send it again' for the sign-up confirmation email. The form around it
/// shows the captcha that [controller] belongs to.
class ResendConfirmation extends StatefulWidget {
  const ResendConfirmation({
    required this.email,
    required this.provider,
    required this.controller,
    this.returnTo,
    super.key,
  });

  final String Function() email;
  final Captcha provider;
  final CaptchaController controller;
  final String? returnTo;

  static const prompt = "Didn't get it? Check spam, or send it again.";
  static const label = 'Send it again';
  static const wait = 'You can send another in a minute.';
  static const sent =
      'If that email needs confirming, a new link is on its way. '
      'You can send another in a minute.';

  @override
  State<ResendConfirmation> createState() => _ResendConfirmationState();
}

class _ResendConfirmationState extends State<ResendConfirmation> {
  bool _sending = false;
  String? _message;
  Timer? _cooldown;

  @override
  void initState() {
    super.initState();
    _awaitCooldown();
  }

  @override
  void dispose() {
    _cooldown?.cancel();
    super.dispose();
  }

  /// Rebuilds once the cooldown ends.
  void _awaitCooldown() {
    final left = context.read<AuthCubit>().resendWait;
    _cooldown?.cancel();
    if (left > Duration.zero) {
      // Re-armed in case the timer fires a moment before the clock is due.
      _cooldown = Timer(left, () {
        setState(() => _message = null);
        _awaitCooldown();
      });
    }
  }

  Future<void> _send() async {
    final cubit = context.read<AuthCubit>();
    final email = widget.email();
    // The button may not have rebuilt yet since these changed. A sign-in in
    // flight still holds the token.
    if (email.isEmpty ||
        _sending ||
        cubit.state is AuthBusy ||
        cubit.resendWait > Duration.zero ||
        widget.provider.enabled && !widget.controller.hasToken) {
      return;
    }
    final token = widget.controller.token;
    // Tokens are single-use: take it, so the form can't send it again.
    widget.controller.reset();
    setState(() {
      _sending = true;
      _message = null;
    });
    final error = await cubit.resendConfirmation(
      email,
      captchaToken: token,
      returnTo: widget.returnTo,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _message = error == null
          ? ResendConfirmation.sent
          : authErrorCopy(error.code);
    });
    _awaitCooldown();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s2,
    children: [
      const Text(ResendConfirmation.prompt),
      ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => LoadingButton(
          label: ResendConfirmation.label,
          variant: AppButtonVariant.secondary,
          expanded: true,
          isLoading: _sending,
          onPressed:
              context.read<AuthCubit>().resendWait > Duration.zero ||
                  widget.provider.enabled && !widget.controller.hasToken
              ? null
              : () => unawaited(_send()),
        ),
      ),
      if (_message case final message?)
        Semantics(liveRegion: true, child: Text(message))
      else if (!_sending &&
          context.read<AuthCubit>().resendWait > Duration.zero)
        const Text(ResendConfirmation.wait),
    ],
  );
}
