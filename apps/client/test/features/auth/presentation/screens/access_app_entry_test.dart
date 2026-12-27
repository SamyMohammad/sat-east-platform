import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/links/external_link_launcher.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/check_inbox_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/set_new_password_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_in_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_up_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/web_only_screen.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/resend_confirmation.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

import 'auth_screen_harness.dart';
import 'fake_captcha.dart';

const _web = 'https://web.example.com/';

void main() {
  final opened = <Uri>[];
  var opens = true;

  setUp(() {
    opened.clear();
    opens = true;
    getIt.registerSingleton<ExternalLinkLauncher>((url) async {
      opened.add(url);
      return opens;
    });
  });
  tearDown(() => getIt.unregister<ExternalLinkLauncher>());

  Future<void> pump(
    WidgetTester tester,
    Widget screen,
    String path, {
    MockAuthCubit? cubit,
    FakeCaptcha? captcha,
    Size size = const Size(360, 640),
  }) => pumpAuthScreen(
    tester,
    cubit: cubit ?? mockCubit(const AuthSignedOut()),
    screen: screen,
    path: path,
    size: size,
    captcha: captcha ?? FakeCaptcha(),
  );

  group('ENT-01: forgot password in the access app', () {
    const screen = ForgotPasswordScreen(accessApp: true, webAppUrl: _web);

    testWidgets('ENT-01: sends the student to the website', (tester) async {
      await pump(tester, screen, '/forgot-password');

      expect(find.byType(TextField), findsNothing);
      expect(find.text('Reset your password on the website'), findsOneWidget);
      expect(find.text('Then come back here and sign in.'), findsOneWidget);
      expect(loadingButton('Back to sign in'), findsOneWidget);
      await tester.tap(loadingButton('Open the website'));
      await tester.pump();

      expect(opened, [
        Uri.parse('https://web.example.com/#/forgot-password'),
      ]);
      expect(find.textContaining('in your browser and'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ENT-01: says what to do when the link does not open', (
      tester,
    ) async {
      opens = false;
      await pump(tester, screen, '/forgot-password');

      await tester.tap(loadingButton('Open the website'));
      await tester.pump();

      expect(find.textContaining('Open the website in your'), findsOneWidget);
    });

    testWidgets('ENT-01: without a web address it says so', (tester) async {
      await pump(
        tester,
        const ForgotPasswordScreen(accessApp: true, webAppUrl: ''),
        '/forgot-password',
      );

      expect(loadingButton('Open the website'), findsNothing);
      expect(find.textContaining('Open the website in your'), findsOneWidget);
    });
  });

  group('ENT-14: the staff page', () {
    testWidgets('ENT-14: opens the website and shows its host', (tester) async {
      await pump(
        tester,
        const WebOnlyScreen(webAppUrl: _web),
        '/web-only',
      );

      expect(find.text('web.example.com'), findsOneWidget);
      expect(loadingButton('Sign out'), findsOneWidget);
      await tester.tap(loadingButton('Open the website'));
      await tester.pump();

      expect(opened, [Uri.parse('https://web.example.com')]);
    });
  });

  group('ENT-07: check your inbox', () {
    MockAuthCubit sent() => mockCubit(const AuthConfirmationSent('a@b.co'));

    testWidgets('ENT-07: the access app says to come back', (tester) async {
      await pump(
        tester,
        const CheckInboxScreen(accessApp: true),
        '/check-inbox',
        cubit: sent(),
      );

      expect(
        find.textContaining(
          'Open the link in your browser to confirm your email. Then come '
          'back to this app and sign in.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('ENT-07: Send it again uses the token once', (tester) async {
      final cubit = sent();
      final captcha = FakeCaptcha();
      await pump(
        tester,
        const CheckInboxScreen(),
        '/check-inbox',
        cubit: cubit,
        captcha: captcha,
      );
      final button = loadingButton(ResendConfirmation.label);
      expect(buttonOf(tester, button).onPressed, isNull);

      await tester.tap(find.text('Solve captcha'));
      await tester.pump();
      await tester.tap(button);
      await tester.pump();

      verify(
        () => cubit.resendConfirmation('a@b.co', captchaToken: 'tok'),
      ).called(1);
      expect(captcha.resets, 1);
      expect(find.text(ResendConfirmation.sent), findsOneWidget);
      expect(buttonOf(tester, button).onPressed, isNull);
    });

    testWidgets('ENT-07: the button returns after the cooldown', (
      tester,
    ) async {
      final cubit = sent();
      when(() => cubit.resendWait).thenReturn(const Duration(seconds: 60));
      await pump(
        tester,
        const CheckInboxScreen(),
        '/check-inbox',
        cubit: cubit,
      );
      await tester.tap(find.text('Solve captcha'));
      await tester.pump();
      final button = loadingButton(ResendConfirmation.label);
      expect(buttonOf(tester, button).onPressed, isNull);

      when(() => cubit.resendWait).thenReturn(Duration.zero);
      await tester.pump(const Duration(seconds: 60));

      expect(buttonOf(tester, button).onPressed, isNotNull);
    });

    testWidgets('ENT-07: a reset link screen has no resend', (tester) async {
      await pump(
        tester,
        const CheckInboxScreen(),
        '/check-inbox',
        cubit: mockCubit(const AuthResetLinkSent('a@b.co')),
      );

      expect(loadingButton(ResendConfirmation.label), findsNothing);
    });

    testWidgets('ENT-07: the unconfirmed banner offers it too', (tester) async {
      final cubit = mockCubit(
        const AuthSignedOut(error: AppError(ErrorCodes.emailNotConfirmed)),
      );
      await pump(
        tester,
        const SignInScreen(),
        '/sign-in',
        cubit: cubit,
        size: const Size(1280, 900),
      );
      await tester.enterText(find.byType(TextField).first, 'a@b.co');
      await tester.tap(find.text('Solve captcha'));
      await tester.pump();

      final button = loadingButton(ResendConfirmation.label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();

      verify(
        () => cubit.resendConfirmation('a@b.co', captchaToken: 'tok'),
      ).called(1);
    });

    testWidgets('ENT-07: a second press before the rebuild sends nothing', (
      tester,
    ) async {
      final cubit = sent();
      await pump(
        tester,
        const CheckInboxScreen(),
        '/check-inbox',
        cubit: cubit,
      );
      await tester.tap(find.text('Solve captcha'));
      await tester.pump();
      final press = tester
          .widget<LoadingButton>(loadingButton(ResendConfirmation.label))
          .onPressed!;

      press();
      press();
      await tester.pump();

      verify(
        () => cubit.resendConfirmation(
          any(),
          captchaToken: any(named: 'captchaToken'),
          returnTo: any(named: 'returnTo'),
        ),
      ).called(1);
    });

    testWidgets('ENT-07: no address, nothing is sent', (tester) async {
      final cubit = mockCubit(
        const AuthSignedOut(error: AppError(ErrorCodes.emailNotConfirmed)),
      );
      await pump(
        tester,
        const SignInScreen(),
        '/sign-in',
        cubit: cubit,
        size: const Size(1264, 681),
      );
      await tester.tap(find.text('Solve captcha'));
      await tester.pump();
      final button = loadingButton(ResendConfirmation.label);
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await tester.pump();

      verifyNever(
        () => cubit.resendConfirmation(
          any(),
          captchaToken: any(named: 'captchaToken'),
          returnTo: any(named: 'returnTo'),
        ),
      );
    });

    testWidgets('ENT-07: a press after Sign in does not reuse its token', (
      tester,
    ) async {
      final cubit = sent();
      await pump(
        tester,
        const CheckInboxScreen(),
        '/check-inbox',
        cubit: cubit,
      );
      await tester.tap(find.text('Solve captcha'));
      await tester.pump();
      final press = tester
          .widget<LoadingButton>(loadingButton(ResendConfirmation.label))
          .onPressed!;

      when(() => cubit.state).thenReturn(const AuthBusy());
      press();
      await tester.pump();

      verifyNever(
        () => cubit.resendConfirmation(
          any(),
          captchaToken: any(named: 'captchaToken'),
          returnTo: any(named: 'returnTo'),
        ),
      );
    });

    testWidgets('ENT-07: a disabled resend says why', (tester) async {
      final cubit = sent();
      when(() => cubit.resendWait).thenReturn(const Duration(seconds: 60));
      await pump(
        tester,
        const CheckInboxScreen(),
        '/check-inbox',
        cubit: cubit,
      );

      expect(find.text('You can send another in a minute.'), findsOneWidget);
      when(() => cubit.resendWait).thenReturn(Duration.zero);
      await tester.pump(const Duration(seconds: 60));
      expect(find.text('You can send another in a minute.'), findsNothing);
    });

    testWidgets('ENT-07: offering it leaves the security check in view', (
      tester,
    ) async {
      final cubit = mockCubit(
        const AuthSignedOut(error: AppError(ErrorCodes.emailNotConfirmed)),
      );
      await pump(
        tester,
        const SignInScreen(),
        '/sign-in',
        cubit: cubit,
        size: const Size(1264, 681),
      );
      final check = find.text('Solve captcha');
      final view = find
          .ancestor(of: check, matching: find.byType(SingleChildScrollView))
          .first;
      void expectInView() {
        expect(
          tester.getRect(check).bottom,
          lessThanOrEqualTo(tester.getRect(view).bottom),
        );
      }

      expectInView();
      await tester.enterText(find.byType(TextField).first, 'a@b.co');
      await tester.tap(check);
      await tester.pump();
      final button = loadingButton(ResendConfirmation.label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(find.text(ResendConfirmation.sent), findsOneWidget);
    });

    testWidgets('ENT-07: sign-in starts with the email filled in', (
      tester,
    ) async {
      await pump(
        tester,
        const SignInScreen(),
        '/sign-in',
        cubit: mockCubit(const AuthSignedOut(email: 'a@b.co')),
      );

      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'a@b.co',
      );
    });
  });

  group('ENT-09: the cursor starts in the first field', () {
    final screens = <String, (Widget, AuthState, String)>{
      'sign in': (const SignInScreen(), const AuthSignedOut(), '/sign-in'),
      'sign up': (const SignUpScreen(), const AuthSignedOut(), '/sign-up'),
      'forgot password': (
        const ForgotPasswordScreen(),
        const AuthSignedOut(),
        '/forgot-password',
      ),
      'new password': (
        const SetNewPasswordScreen(),
        const AuthRecovery(),
        '/reset-password',
      ),
    };
    for (final MapEntry(:key, value: (screen, state, path))
        in screens.entries) {
      testWidgets(
        'ENT-09: $key, on desktop only',
        (tester) async {
          await pump(
            tester,
            screen,
            path,
            cubit: mockCubit(state),
            size: const Size(1280, 800),
          );

          final field = tester.widget<EditableText>(
            find.byType(EditableText).first,
          );
          expect(
            field.focusNode.hasFocus,
            defaultTargetPlatform == TargetPlatform.windows,
          );
        },
        variant: const TargetPlatformVariant({
          TargetPlatform.android,
          TargetPlatform.windows,
        }),
      );
    }
  });
}
