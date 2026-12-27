import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_state.dart';
import 'package:sat_east_client/features/auth/presentation/screens/sign_up_screen.dart';

import 'auth_screen_harness.dart';
import 'fake_captcha.dart';

/// A captcha box of Turnstile's real size.
class _BoxCaptcha implements Captcha {
  int builds = 0;

  @override
  bool get enabled => true;

  @override
  Widget buildView(CaptchaController controller) {
    // As while the real check loads: its label adds height.
    controller.initStatus(CaptchaStatus.loading);
    return _Box(() => builds++);
  }
}

class _Box extends StatefulWidget {
  const _Box(this.onCreate);

  final VoidCallback onCreate;

  @override
  State<_Box> createState() => _BoxState();
}

class _BoxState extends State<_Box> {
  @override
  void initState() {
    super.initState();
    widget.onCreate();
  }

  @override
  Widget build(BuildContext context) =>
      const SizedBox(key: ValueKey('captcha-box'), width: 300, height: 65);
}

void main() {
  final box = find.byKey(const ValueKey('captcha-box'));

  Future<_BoxCaptcha> pump(WidgetTester tester, Size size) async {
    final captcha = _BoxCaptcha();
    await pumpAuthScreen(
      tester,
      cubit: mockCubit(const AuthSignedOut()),
      screen: const SignUpScreen(),
      path: '/sign-up',
      size: size,
      captcha: captcha,
    );
    return captcha;
  }

  void expectFullyVisible(WidgetTester tester, Size size, double keyboard) {
    final rect = tester.getRect(box);
    expect(rect.height, 65);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(size.height - keyboard));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(size.width));
    // Nothing can scroll it out of view.
    expect(
      find.ancestor(of: box, matching: find.byType(Scrollable)),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  }

  for (final size in const [
    Size(1264, 681),
    Size(1536, 785),
    Size(768, 785),
    Size(360, 640),
  ]) {
    testWidgets('ENT-03: the security check is fully visible at $size', (
      tester,
    ) async {
      await pump(tester, size);

      expectFullyVisible(tester, size, 0);
      expect(find.text('Terms'), findsOneWidget);
      expect(
        tester.getRect(loadingButton('Create account')).bottom,
        lessThanOrEqualTo(size.height),
      );
    });
  }

  testWidgets('ENT-03: the first field is reachable on a 360 phone', (
    tester,
  ) async {
    await pump(tester, const Size(360, 640));

    expect(find.byType(TextField).first.hitTestable(), findsOneWidget);
  });

  testWidgets('ENT-03: it stays visible, and is not rebuilt, with the '
      'keyboard open at 360', (tester) async {
    const size = Size(360, 640);
    final captcha = await pump(tester, size);

    await tester.tap(find.byType(TextField).first);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    expectFullyVisible(tester, size, 300);
    expect(captcha.builds, 1);
    expect(find.byType(TextField).first.hitTestable(), findsOneWidget);
  });

  testWidgets('ENT-03: says what is missing under the disabled button', (
    tester,
  ) async {
    await pump(tester, const Size(1264, 681));

    expect(
      find.text(
        'To continue, add your name, a valid email, '
        'a password that meets the rules.',
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).at(0), 'Sam Ali');
    await tester.enterText(find.byType(TextField).at(1), 'a@b.co');
    await tester.enterText(find.byType(TextField).at(2), 'Password1');
    await tester.pump();

    expect(
      find.text('Complete the security check to continue.'),
      findsOneWidget,
    );
  });

  testWidgets('ENT-09: crossing the 960 breakpoint keeps the form and its '
      'security check', (tester) async {
    final captcha = FakeCaptcha();
    final cubit = mockCubit(const AuthSignedOut());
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
    await tester.tap(find.text('Solve captcha'));
    await tester.pump();

    for (final size in const [Size(800, 800), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.text('Sam Ali'), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).at(2))
            .focusNode
            .hasFocus,
        isTrue,
      );
    }
    await tester.tap(loadingButton('Create account'));
    await tester.pump();

    verify(
      () => cubit.signUp(
        'a@b.co',
        'Password1',
        'Sam Ali',
        captchaToken: 'tok',
      ),
    ).called(1);
    // The check on screen is the one told to start over.
    expect(captcha.resets, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ENT-15: the access app mentions no receipts', (tester) async {
    await pumpAuthScreen(
      tester,
      cubit: mockCubit(const AuthSignedOut()),
      screen: const SignUpScreen(accessApp: true),
      path: '/sign-up',
      size: const Size(1264, 681),
    );

    expect(
      find.textContaining('Confirmation and reset links go there.'),
      findsOneWidget,
    );
    expect(find.textContaining('Receipts'), findsNothing);
  });
}
