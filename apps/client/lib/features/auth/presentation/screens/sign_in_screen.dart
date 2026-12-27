import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/return_path.dart';
import 'package:sat_east_client/features/auth/presentation/auth_copy.dart';
import 'package:sat_east_client/features/auth/presentation/autofocus.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_card.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_footer_link.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/captcha_slot.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/pending_submit.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/resend_confirmation.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({this.returnTo, this.accessApp, super.key});

  /// Access app: says the website account works here (null follows
  /// [Env.isAccessApp]).
  final bool? accessApp;

  /// A checkout path to return to after auth (PAY-02); kept on the links to
  /// sign-up.
  final String? returnTo;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  final _captcha = CaptchaController();
  final Captcha _provider = getIt<Captcha>();
  late final _pending = PendingSubmit(
    captcha: _captcha,
    fields: [_email, _password],
    onToken: _submitPending,
  );
  late final _form = Listenable.merge([_email, _password, _captcha]);

  /// The address of the last attempt, for 'Send it again'.
  String? _submitted;

  /// The email came from the check-inbox screen.
  bool _prefilled = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AuthCubit>().state;
    if (state is AuthSignedOut && state.email != null) {
      _email.text = state.email!;
      _prefilled = true;
    }
    // Drop an error left over from the other auth screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AuthCubit>().clearFormError();
      }
    });
  }

  @override
  void dispose() {
    _pending.dispose();
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    _captcha.dispose();
    super.dispose();
  }

  bool get _filled =>
      _email.text.trim().isNotEmpty && _password.text.isNotEmpty;

  bool get _hasToken => !_provider.enabled || _captcha.hasToken;

  void _submit() {
    final cubit = context.read<AuthCubit>();
    if (cubit.state is AuthBusy || !_filled) return;
    if (!_hasToken) {
      _pending.wait();
      return;
    }
    unawaited(_signIn(cubit));
  }

  void _submitPending() {
    // Not while this screen is being left.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) _submit();
  }

  Future<void> _signIn(AuthCubit cubit) async {
    final email = _submitted = _email.text.trim();
    await cubit.signIn(
      email,
      _password.text,
      captchaToken: _captcha.token,
    );
    // Tokens are single-use, whatever the outcome.
    if (mounted) _captcha.reset();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AuthCard(
      showWelcomeIllustration: true,
      children: [
        Text('Sign in', style: theme.textTheme.headlineSmall),
        Text(
          widget.accessApp ?? Env.isAccessApp
              ? LearningCopy.accessAppSignInSubtitle
              : 'Your path is where you left it.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        BlocSelector<AuthCubit, AuthState, String?>(
          selector: _bannerMessage,
          builder: (context, message) => message == null
              ? const SizedBox.shrink()
              : AppBanner(message: message, kind: AppBannerKind.error),
        ),
        AuthTextField(
          label: 'Email',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          autofocus: !_prefilled && autofocusAuthField(context),
          onSubmitted: (_) => _passwordFocus.requestFocus(),
        ),
        AuthTextField(
          label: 'Password',
          controller: _password,
          focusNode: _passwordFocus,
          isPassword: true,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          autofocus: _prefilled && autofocusAuthField(context),
          onSubmitted: (_) => _submit(),
        ),
        if (_provider.enabled)
          CaptchaSlot(captcha: _provider, controller: _captcha),
        BlocSelector<AuthCubit, AuthState, bool>(
          selector: (state) => state is AuthBusy,
          builder: (context, busy) => ListenableBuilder(
            listenable: _form,
            builder: (context, _) => LoadingButton(
              label: 'Sign in',
              isLoading: busy,
              expanded: true,
              onPressed: _filled && _hasToken ? _submit : null,
            ),
          ),
        ),
        PendingSubmitNotice(_pending),
        BlocSelector<AuthCubit, AuthState, bool>(
          selector: (state) =>
              state is AuthSignedOut &&
              state.errorFor(AuthForm.signIn)?.code ==
                  ErrorCodes.emailNotConfirmed,
          builder: (context, unconfirmed) => unconfirmed
              ? ResendConfirmation(
                  email: () => _submitted ?? _email.text.trim(),
                  provider: _provider,
                  controller: _captcha,
                  returnTo: widget.returnTo,
                )
              : const SizedBox.shrink(),
        ),
        const AuthFooterLink(
          prompt: '',
          linkLabel: 'Forgot password?',
          path: AppRoutes.forgotPassword,
        ),
        AuthFooterLink(
          prompt: 'New here?',
          linkLabel: 'Create an account',
          path: withReturnTo(AppRoutes.signUp, widget.returnTo),
        ),
        const AuthFooterLink(
          prompt: '',
          linkLabel: 'Browse courses',
          path: AppRoutes.catalogue,
        ),
      ],
    );
  }

  static String? _bannerMessage(AuthState state) {
    if (state is! AuthSignedOut) return null;
    // Sign-up-only codes belong to the sign-up screen.
    if (state.errorFor(AuthForm.signIn) case final error?
        when error.code != ErrorCodes.emailTaken &&
            error.code != ErrorCodes.weakPassword) {
      return authErrorCopy(error.code);
    }
    if (state.reason case final reason?) return signOutReasonCopy(reason);
    return null;
  }
}
