import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/links/web_app_links.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/domain/form_rules.dart';
import 'package:sat_east_client/features/auth/presentation/auth_copy.dart';
import 'package:sat_east_client/features/auth/presentation/autofocus.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_card.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/captcha_slot.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/open_website_button.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/pending_submit.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_illustration.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.accessApp, this.webAppUrl});

  /// Off the web a reset can't finish in the app: its PKCE verifier would
  /// stay here while the email link opens a browser (null follows
  /// [Env.isAccessApp]).
  final bool? accessApp;

  /// Null follows [Env.webAppUrl].
  final String? webAppUrl;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _captcha = CaptchaController();
  final Captcha _provider = getIt<Captcha>();
  late final _pending = PendingSubmit(
    captcha: _captcha,
    fields: [_email],
    onToken: _submitPending,
  );

  bool get _filled => FormRules.looksLikeEmail(_email.text);

  bool get _hasToken => !_provider.enabled || _captcha.hasToken;

  @override
  void initState() {
    super.initState();
    // Drop an error left over from another auth screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AuthCubit>().clearFormError(AuthForm.forgotPassword);
      }
    });
  }

  @override
  void dispose() {
    _pending.dispose();
    _email.dispose();
    _captcha.dispose();
    super.dispose();
  }

  void _submit() {
    final cubit = context.read<AuthCubit>();
    if (!_filled || cubit.state is AuthBusy) return;
    if (!_hasToken) {
      _pending.wait();
      return;
    }
    unawaited(_request(cubit));
  }

  void _submitPending() {
    // Not while this screen is being left.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) _submit();
  }

  Future<void> _request(AuthCubit cubit) async {
    await cubit.requestPasswordReset(
      _email.text.trim(),
      captchaToken: _captcha.token,
    );
    // Tokens are single-use, whatever the outcome.
    if (mounted) _captcha.reset();
  }

  Widget _backToSignIn(BuildContext context) => LoadingButton(
    label: 'Back to sign in',
    variant: AppButtonVariant.tertiary,
    onPressed: () {
      context.read<AuthCubit>().clearError();
      context.go(AppRoutes.signIn);
    },
  );

  Widget _onTheWebsite(BuildContext context) => AuthCard(
    illustration: AppIllustrationName.resetPassword,
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s2,
      children: [
        OpenWebsiteButton(
          url: WebAppLinks(widget.webAppUrl).page(AppRoutes.forgotPassword),
          fallback:
              "Open the website in your browser and choose 'Forgot password?' "
              'there.',
        ),
        const Text(
          'Then come back here and sign in.',
          textAlign: TextAlign.center,
        ),
        _backToSignIn(context),
      ],
    ),
    children: [
      Text(
        'Reset your password on the website',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const Text(
        'Ask for a reset link there and choose your new password in the '
        'browser.',
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => widget.accessApp ?? Env.isAccessApp
      ? _onTheWebsite(context)
      : _resetForm(context);

  Widget _resetForm(BuildContext context) => AuthCard(
    illustration: AppIllustrationName.resetPassword,
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BlocSelector<AuthCubit, AuthState, bool>(
          selector: (state) => state is AuthBusy,
          builder: (context, busy) => ListenableBuilder(
            listenable: Listenable.merge([_email, _captcha]),
            builder: (context, _) => LoadingButton(
              label: 'Send reset link',
              expanded: true,
              isLoading: busy,
              onPressed: _filled && _hasToken ? _submit : null,
            ),
          ),
        ),
        PendingSubmitNotice(_pending),
        _backToSignIn(context),
      ],
    ),
    children: [
      Text(
        'Reset your password',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      BlocSelector<AuthCubit, AuthState, String?>(
        selector: (state) => state is AuthSignedOut
            ? state.errorFor(AuthForm.forgotPassword)?.code
            : null,
        builder: (context, code) => code == null
            ? const SizedBox.shrink()
            : AppBanner(
                message: authErrorCopy(code),
                kind: AppBannerKind.error,
              ),
      ),
      AuthTextField(
        label: 'Email',
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.email],
        autofocus: autofocusAuthField(context),
        onSubmitted: (_) => _submit(),
      ),
      if (_provider.enabled)
        CaptchaSlot(captcha: _provider, controller: _captcha),
    ],
  );
}
