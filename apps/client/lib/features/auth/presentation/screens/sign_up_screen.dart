import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/return_path.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/domain/form_rules.dart';
import 'package:sat_east_client/features/auth/presentation/auth_copy.dart';
import 'package:sat_east_client/features/auth/presentation/autofocus.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_card.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_footer_link.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/captcha_slot.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/legal_agreement_line.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/pending_submit.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({this.returnTo, this.accessApp, super.key});

  /// Access app: no receipts to mention (null follows [Env.isAccessApp]).
  final bool? accessApp;

  /// A checkout path to return to after auth (PAY-02): sent with the sign-up
  /// (confirmation link) and kept on the links to sign-in.
  final String? returnTo;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _captcha = CaptchaController();
  final Captcha _provider = getIt<Captcha>();
  late final Listenable _form = Listenable.merge([
    _name,
    _email,
    _password,
    _captcha,
  ]);
  late final _pending = PendingSubmit(
    captcha: _captcha,
    fields: [_name, _email, _password],
    onToken: _submitPending,
  );

  @override
  void initState() {
    super.initState();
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
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _captcha.dispose();
    super.dispose();
  }

  bool get _filled =>
      _name.text.trim().isNotEmpty &&
      FormRules.looksLikeEmail(_email.text) &&
      FormRules.passwordRules(_password.text).allMet;

  bool get _hasToken => !_provider.enabled || _captcha.hasToken;

  /// What keeps the button disabled; null when nothing does.
  String? get _missing {
    final fields = [
      if (_name.text.trim().isEmpty) 'your name',
      if (!FormRules.looksLikeEmail(_email.text)) 'a valid email',
      if (!FormRules.passwordRules(_password.text).allMet)
        'a password that meets the rules',
    ];
    if (fields.isNotEmpty) return 'To continue, add ${fields.join(', ')}.';
    return _hasToken ? null : 'Complete the security check to continue.';
  }

  void _submit() {
    final cubit = context.read<AuthCubit>();
    if (!_filled || cubit.state is AuthBusy) return;
    if (!_hasToken) {
      _pending.wait();
      return;
    }
    unawaited(_signUp(cubit));
  }

  void _submitPending() {
    // Not while this screen is being left.
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) _submit();
  }

  Future<void> _signUp(AuthCubit cubit) async {
    await cubit.signUp(
      _email.text.trim(),
      _password.text,
      _name.text.trim(),
      captchaToken: _captcha.token,
      returnTo: widget.returnTo,
    );
    // Tokens are single-use, whatever the outcome.
    if (mounted) _captcha.reset();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    // The security check and the button are always pinned (on Windows the
    // check is hidden unless it is fully on screen). The rest is pinned only
    // while there is room for it.
    final media = MediaQuery.of(context);
    // Larger text needs the room sooner.
    final height =
        (media.size.height - media.viewInsets.bottom) /
        (media.textScaler.scale(14) / 14);
    final pinTerms = height >= 660;
    final pinSignIn = height >= 700;
    final signInLink = AuthFooterLink(
      prompt: 'Already have an account?',
      linkLabel: 'Sign in',
      path: withReturnTo(AppRoutes.signIn, widget.returnTo),
    );
    return AuthCard(
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s2,
        children: [
          // Keyed so the check is not rebuilt when the rest moves.
          if (_provider.enabled)
            CaptchaSlot(
              key: const ValueKey('sign-up-captcha'),
              captcha: _provider,
              controller: _captcha,
            ),
          if (pinTerms) const LegalAgreementLine(),
          BlocSelector<AuthCubit, AuthState, bool>(
            selector: (state) => state is AuthBusy,
            builder: (context, busy) => ListenableBuilder(
              listenable: _form,
              builder: (context, _) => LoadingButton(
                label: 'Create account',
                isLoading: busy,
                expanded: true,
                onPressed: _filled && _hasToken ? _submit : null,
              ),
            ),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([_form, _pending]),
            builder: (context, _) {
              // With the keyboard open the field list would push the form
              // out; the fields are what is being typed.
              final message = _pending.waiting
                  ? PendingSubmitNotice.message
                  : pinTerms || _filled
                  ? _missing
                  : null;
              return message == null
                  ? const SizedBox.shrink()
                  : Semantics(
                      liveRegion: _pending.waiting,
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    );
            },
          ),
          if (pinSignIn) signInLink,
        ],
      ),
      children: [
        Text('Create your account', style: theme.textTheme.headlineSmall),
        Text(
          widget.accessApp ?? Env.isAccessApp
              ? 'Use the email you check most. '
                    'Confirmation and reset links go there.'
              : 'Use the email you check most. '
                    'Receipts and reset links go there.',
          style: muted,
        ),
        if (widget.accessApp ?? Env.isAccessApp)
          Text(LearningCopy.accessAppSignUpNote, style: muted),
        BlocSelector<AuthCubit, AuthState, String?>(
          selector: _bannerMessage,
          builder: (context, message) => message == null
              ? const SizedBox.shrink()
              : AppBanner(message: message, kind: AppBannerKind.error),
        ),
        AuthTextField(
          label: 'Full name',
          controller: _name,
          keyboardType: TextInputType.name,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          autofocus: autofocusAuthField(context),
          onSubmitted: (_) => _emailFocus.requestFocus(),
        ),
        BlocSelector<AuthCubit, AuthState, bool>(
          selector: (state) => _errorCode(state) == ErrorCodes.emailTaken,
          builder: (context, taken) => AuthTextField(
            label: 'Email',
            controller: _email,
            focusNode: _emailFocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            onSubmitted: (_) => _passwordFocus.requestFocus(),
            error: taken ? _EmailTakenError(returnTo: widget.returnTo) : null,
          ),
        ),
        BlocSelector<AuthCubit, AuthState, bool>(
          selector: (state) => _errorCode(state) == ErrorCodes.weakPassword,
          builder: (context, weak) => AuthTextField(
            label: 'Password',
            controller: _password,
            focusNode: _passwordFocus,
            isPassword: true,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) => _submit(),
            error: weak ? Text(authErrorCopy(ErrorCodes.weakPassword)) : null,
          ),
        ),
        ListenableBuilder(
          listenable: _password,
          builder: (context, _) =>
              _PasswordRules(FormRules.passwordRules(_password.text)),
        ),
        if (!pinTerms) const LegalAgreementLine(),
        if (!pinSignIn) signInLink,
      ],
    );
  }

  static String? _errorCode(AuthState state) =>
      state is AuthSignedOut ? state.errorFor(AuthForm.signUp)?.code : null;

  /// Field-level errors show inline; everything else uses the banner.
  static String? _bannerMessage(AuthState state) {
    final code = _errorCode(state);
    if (code == null ||
        code == ErrorCodes.emailTaken ||
        code == ErrorCodes.weakPassword ||
        // Sign-in-only codes belong to the sign-in screen.
        code == ErrorCodes.invalidCredentials ||
        code == ErrorCodes.emailNotConfirmed) {
      return null;
    }
    return authErrorCopy(code);
  }
}

class _EmailTakenError extends StatelessWidget {
  const _EmailTakenError({this.returnTo});

  final String? returnTo;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpace.s2,
    children: [
      const Text('This email already has an account.'),
      LoadingButton(
        label: 'Sign in instead',
        variant: AppButtonVariant.tertiary,
        onPressed: () => context.go(withReturnTo(AppRoutes.signIn, returnTo)),
      ),
    ],
  );
}

class _PasswordRules extends StatelessWidget {
  const _PasswordRules(this.rules);

  final PasswordRules rules;

  @override
  Widget build(BuildContext context) {
    const base = 'At least ${FormRules.minPasswordLength} characters';
    final length = rules.hasMinLength ? base : '$base · ${rules.length} so far';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.s1,
      children: [
        _Rule(label: length, met: rules.hasMinLength),
        _Rule(label: 'A number', met: rules.hasNumber),
        _Rule(label: 'A letter', met: rules.hasLetter),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = met
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      label: '$label, ${met ? 'met' : 'not met'}',
      excludeSemantics: true,
      child: Row(
        spacing: AppSpace.s2,
        children: [
          Icon(
            met ? AppIcons.correct : AppIcons.unselected,
            size: AppSize.iconStatus,
            color: color,
          ),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
