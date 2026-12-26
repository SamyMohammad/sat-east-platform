import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/captcha/turnstile_captcha_native.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_in_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_up_screen.dart';

import '../../../../core/captcha/fake_webview_platform.dart';
import 'auth_screen_harness.dart';

const _phone = Size(360, 800);
const _resetScript = 'window.captchaReset()';

bool _enabled(WidgetTester tester, String label) =>
    buttonOf(tester, loadingButton(label)).onPressed != null;

/// One screen of the three that carry the captcha.
typedef _Case = ({
  String name,
  String path,
  Widget screen,
  String submit,
  Future<void> Function(WidgetTester) fill,
  void Function(MockAuthCubit cubit, String token) verifySubmitted,
});

final _cases = <_Case>[
  (
    name: 'sign in',
    path: '/sign-in',
    screen: const SignInScreen(),
    submit: 'Sign in',
    fill: (tester) async {
      await tester.enterText(find.byType(TextField).at(0), 'a@b.co');
      await tester.enterText(find.byType(TextField).at(1), 'Password1');
    },
    verifySubmitted: (cubit, token) => verify(
      () => cubit.signIn('a@b.co', 'Password1', captchaToken: token),
    ).called(1),
  ),
  (
    name: 'sign up',
    path: '/sign-up',
    screen: const SignUpScreen(),
    submit: 'Create account',
    fill: (tester) async {
      await tester.enterText(find.byType(TextField).at(0), 'Sam Ali');
      await tester.enterText(find.byType(TextField).at(1), 'a@b.co');
      await tester.enterText(find.byType(TextField).at(2), 'Password1');
    },
    verifySubmitted: (cubit, token) => verify(
      () => cubit.signUp('a@b.co', 'Password1', 'Sam Ali', captchaToken: token),
    ).called(1),
  ),
  (
    name: 'forgot password',
    path: '/forgot-password',
    screen: const ForgotPasswordScreen(),
    submit: 'Send reset link',
    fill: (tester) async {
      await tester.enterText(find.byType(TextField), 'a@b.co');
    },
    verifySubmitted: (cubit, token) => verify(
      () => cubit.requestPasswordReset('a@b.co', captchaToken: token),
    ).called(1),
  ),
];

void main() {
  late FakeWebViewPlatform platform;

  setUp(() => platform = FakeWebViewPlatform()..install());

  Future<MockAuthCubit> pump(WidgetTester tester, _Case c) async {
    final cubit = mockCubit(const AuthSignedOut());
    await pumpAuthScreen(
      tester,
      cubit: cubit,
      screen: c.screen,
      path: c.path,
      size: _phone,
      // Injected, so a Windows host never touches path_provider or WebView2.
      captcha: TurnstileWebViewCaptcha(
        siteKey: '1x00000000000000000000AA',
        webAppUrl: 'https://sat-staging.pages.dev',
        windowsDataFolder: () async => 'unused',
        closeWindowsView: (_) async {},
      ),
    );
    await c.fill(tester);
    await tester.pump();
    return cubit;
  }

  for (final c in _cases) {
    group('A4: ${c.name} with the native captcha', () {
      testWidgets('A4: submit is off until the page posts a token', (
        tester,
      ) async {
        await pump(tester, c);
        platform.controller.ready();
        await tester.pump();

        expect(_enabled(tester, c.submit), isFalse);

        platform.controller.token('tok-native');
        await tester.pump();

        expect(_enabled(tester, c.submit), isTrue);
      });

      testWidgets('A4: submit sends the token, then runs the reset script', (
        tester,
      ) async {
        final cubit = await pump(tester, c);
        platform.controller
          ..ready()
          ..token('tok-native');
        await tester.pump();

        await tester.tap(loadingButton(c.submit));
        await tester.pump();

        c.verifySubmitted(cubit, 'tok-native');
        expect(platform.controller.scripts, [_resetScript]);
        expect(_enabled(tester, c.submit), isFalse);
      });

      testWidgets('A4: no overflow at 360 px when ready', (tester) async {
        await pump(tester, c);
        platform.controller.ready();
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('fake-webview')), findsOneWidget);
      });

      testWidgets('A4: no overflow at 360 px when failed', (tester) async {
        await pump(tester, c);
        platform.controller.error('110200');
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text("The security check didn't load."), findsOneWidget);
        expect(_enabled(tester, c.submit), isFalse);
      });
    });
  }
}
