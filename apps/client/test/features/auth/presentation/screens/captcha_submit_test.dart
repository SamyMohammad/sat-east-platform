import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_in_screen.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_up_screen.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/captcha_slot.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/pending_submit.dart';

import 'auth_screen_harness.dart';

/// Hands the test the form's controller, to play the view's part.
class _Captcha implements Captcha {
  late CaptchaController controller;

  @override
  bool get enabled => true;

  @override
  Widget buildView(CaptchaController controller) {
    this.controller = controller;
    return const SizedBox(height: 65);
  }
}

const String _waiting = PendingSubmitNotice.message;

void main() {
  late _Captcha captcha;
  late MockAuthCubit cubit;

  Future<void> pumpSignIn(WidgetTester tester) async {
    captcha = _Captcha();
    cubit = mockCubit(const AuthSignedOut());
    await pumpAuthScreen(
      tester,
      cubit: cubit,
      screen: const SignInScreen(),
      path: '/sign-in',
      size: const Size(1280, 800),
      captcha: captcha,
    );
  }

  Future<void> pressEnter(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
  }

  Future<void> fillAndEnter(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).at(0), 'a@b.co');
    await tester.enterText(find.byType(TextField).at(1), 'Password1');
    await pressEnter(tester);
  }

  Future<void> solve(WidgetTester tester, [String token = 'tok']) async {
    captcha.controller.setToken(token);
    await tester.pump();
  }

  void neverSignedIn() => verifyNever(
    () => cubit.signIn(any(), any(), captchaToken: any(named: 'captchaToken')),
  );

  testWidgets('ENT-09: Sign in needs both fields, even with a token', (
    tester,
  ) async {
    await pumpSignIn(tester);
    await solve(tester);
    bool enabled() =>
        buttonOf(tester, loadingButton('Sign in')).onPressed != null;

    expect(enabled(), isFalse);
    await tester.enterText(find.byType(TextField).at(0), 'a@b.co');
    await tester.pump();
    expect(enabled(), isFalse);
    await tester.enterText(find.byType(TextField).at(1), 'Password1');
    await tester.pump();
    expect(enabled(), isTrue);
  });

  testWidgets('ENT-09: Enter before the token submits once when it comes', (
    tester,
  ) async {
    await pumpSignIn(tester);
    await fillAndEnter(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);

    expect(find.text(_waiting), findsOneWidget);
    neverSignedIn();

    await solve(tester);
    await solve(tester, 'second');

    final calls = verify(
      () => cubit.signIn(
        captureAny(),
        captureAny(),
        captchaToken: captureAny(named: 'captchaToken'),
      ),
    );
    expect(calls.callCount, 1);
    expect(calls.captured, ['a@b.co', 'Password1', 'tok']);
    expect(find.text(_waiting), findsNothing);
  });

  testWidgets('ENT-09: editing a field cancels the pending submit', (
    tester,
  ) async {
    await pumpSignIn(tester);
    await fillAndEnter(tester);

    await tester.enterText(find.byType(TextField).at(1), 'Password2');
    await solve(tester);

    neverSignedIn();
    expect(find.text(_waiting), findsNothing);
  });

  testWidgets('ENT-09: a failed check cancels the pending submit', (
    tester,
  ) async {
    await pumpSignIn(tester);
    await fillAndEnter(tester);

    captcha.controller.setStatus(CaptchaStatus.failed);
    await tester.pump();
    await solve(tester);

    neverSignedIn();
    expect(find.text(_waiting), findsNothing);
  });

  testWidgets('ENT-09: leaving cancels the pending submit', (tester) async {
    await pumpSignIn(tester);
    await fillAndEnter(tester);
    final controller = captcha.controller;

    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pump();
    // The check answers while the screen is on its way out.
    expect(find.byType(SignInScreen, skipOffstage: false), findsOneWidget);
    controller.setToken('late');
    await tester.pumpAndSettle();

    neverSignedIn();
  });

  testWidgets('ENT-09: a loading label shows while the check loads', (
    tester,
  ) async {
    await pumpSignIn(tester);
    captcha.controller.setStatus(CaptchaStatus.loading);
    await tester.pump();
    expect(find.text(CaptchaSlot.loading), findsOneWidget);

    await solve(tester);
    expect(find.text(CaptchaSlot.loading), findsNothing);
  });

  testWidgets('ENT-09: sign-up keeps a pending submit too', (tester) async {
    captcha = _Captcha();
    cubit = mockCubit(const AuthSignedOut());
    await pumpAuthScreen(
      tester,
      cubit: cubit,
      screen: const SignUpScreen(),
      path: '/sign-up',
      size: const Size(1280, 800),
      captcha: captcha,
    );
    await tester.enterText(find.byType(TextField).at(0), 'Sam Ali');
    await tester.enterText(find.byType(TextField).at(1), 'a@b.co');
    await tester.enterText(find.byType(TextField).at(2), 'Password1');
    await pressEnter(tester);

    expect(find.text(_waiting), findsOneWidget);
    await solve(tester);

    verify(
      () => cubit.signUp(
        'a@b.co',
        'Password1',
        'Sam Ali',
        captchaToken: 'tok',
      ),
    ).called(1);
  });

  testWidgets('ENT-09: forgot password keeps a pending submit too', (
    tester,
  ) async {
    captcha = _Captcha();
    cubit = mockCubit(const AuthSignedOut());
    await pumpAuthScreen(
      tester,
      cubit: cubit,
      screen: const ForgotPasswordScreen(),
      path: '/forgot-password',
      size: const Size(1280, 800),
      captcha: captcha,
    );
    await tester.enterText(find.byType(TextField), 'a@b.co');
    await pressEnter(tester);
    await solve(tester);

    verify(
      () => cubit.requestPasswordReset('a@b.co', captchaToken: 'tok'),
    ).called(1);
  });
}
