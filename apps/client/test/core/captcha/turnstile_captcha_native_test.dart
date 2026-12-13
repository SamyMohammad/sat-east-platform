import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/captcha/turnstile_captcha_native.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fake_webview_platform.dart';

const _key = '1x00000000000000000000AA';
const _origin = 'https://sat-staging.pages.dev';
const _failedCopy = "The security check didn't load.";

class _RecordingReporter implements ErrorReporter {
  final List<Object> errors = [];

  @override
  Future<void> captureError(
    Object error,
    StackTrace? stackTrace, {
    String? hint,
  }) async => errors.add(error);

  @override
  Future<void> setUser(String userId) async {}

  @override
  Future<void> clearUser() async {}
}

void main() {
  late FakeWebViewPlatform platform;
  late CaptchaController controller;
  late _RecordingReporter reporter;
  late List<Uri> opened;
  late DateTime clock;

  setUp(() {
    platform = FakeWebViewPlatform()..install();
    controller = CaptchaController();
    reporter = _RecordingReporter();
    opened = [];
    clock = DateTime.utc(2026, 12, 12, 10);
  });

  Future<void> pump(
    WidgetTester tester, {
    String webAppUrl = _origin,
    Brightness brightness = Brightness.light,
    FakeWebViewPlatform? using,
  }) async {
    if (using != null) {
      platform = using..install();
    }
    final captcha = TurnstileWebViewCaptcha(
      siteKey: _key,
      webAppUrl: webAppUrl,
      reporter: reporter,
      openLink: (url) async {
        opened.add(url);
        return true;
      },
      now: () => clock,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: brightness == Brightness.dark
            ? AppTheme.dark()
            : AppTheme.light(),
        home: Scaffold(body: captcha.buildView(controller)),
      ),
    );
    await tester.pump();
  }

  // Ends a test with the view disposed, so no watchdog timer is left pending.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Finder failed() => find.text(_failedCopy);
  Finder webview() => find.byKey(const ValueKey('fake-webview'));

  group('A4: createCaptcha', () {
    Captcha forPlatform(TargetPlatform p, {String key = _key}) {
      debugDefaultTargetPlatformOverride = p;
      try {
        return createCaptcha(key, webAppUrl: _origin);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    test('A4: an empty key turns the captcha off', () {
      expect(forPlatform(TargetPlatform.android, key: ''), isA<NoCaptcha>());
    });

    test('A4: a platform without a WebView turns the captcha off', () {
      expect(forPlatform(TargetPlatform.windows), isA<NoCaptcha>());
    });

    test('A4: Android and iOS with a key are enabled', () {
      for (final p in [TargetPlatform.android, TargetPlatform.iOS]) {
        final captcha = forPlatform(p);
        expect(captcha.enabled, isTrue, reason: '$p');
        expect(captcha, isA<TurnstileWebViewCaptcha>());
      }
    });
  });

  group('A4: setup', () {
    testWidgets('A4: channel and delegate are set before the first load', (
      tester,
    ) async {
      await pump(tester);

      expect(platform.controller.log, [
        'javascript:unrestricted',
        'background',
        'channel:CaptchaBridge',
        'delegate',
        'load',
      ]);
      await unmount(tester);
    });

    testWidgets('A4: the URL carries the key, theme and attempt', (
      tester,
    ) async {
      await pump(tester);

      final uri = platform.controller.loads.single;
      expect(uri.host, 'sat-staging.pages.dev');
      expect(uri.path, '/app-captcha/');
      expect(uri.queryParameters, {
        'sitekey': _key,
        'theme': 'light',
        'attempt': '1',
      });
      await unmount(tester);
    });

    testWidgets('A4: a dark theme loads the dark page', (tester) async {
      await pump(tester, brightness: Brightness.dark);

      expect(platform.controller.loads.single.queryParameters['theme'], 'dark');
      await unmount(tester);
    });

    testWidgets('A4: the WebView shows while the page loads', (tester) async {
      await pump(tester);

      expect(webview(), findsOneWidget);
      expect(failed(), findsNothing);
      await unmount(tester);
    });
  });

  group('A4: page messages', () {
    testWidgets('A4: a token enables the controller', (tester) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-1');
      await tester.pump();

      expect(controller.token, 'tok-1');
      await unmount(tester);
    });

    testWidgets('A4: expired clears the token and keeps the widget', (
      tester,
    ) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-1')
        ..expired();
      await tester.pump();

      expect(controller.hasToken, isFalse);
      expect(webview(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('A4: a non-fatal error clears the token and keeps the widget', (
      tester,
    ) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-1')
        ..error('110600');
      await tester.pump();

      expect(controller.hasToken, isFalse);
      expect(webview(), findsOneWidget);
      expect(failed(), findsNothing);
      await unmount(tester);
    });

    testWidgets('A4: an unparsable message is ignored', (tester) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-1')
        ..post('not json')
        ..post({'type': 'token', 'token': ''});
      await tester.pump();

      expect(controller.token, 'tok-1');
      await unmount(tester);
    });
  });

  group('A4: failed state', () {
    testWidgets('A4: a fatal code fails the view and clears the token', (
      tester,
    ) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-1')
        ..error('200100');
      await tester.pump();

      expect(failed(), findsOneWidget);
      expect(controller.hasToken, isFalse);
      await unmount(tester);
    });

    testWidgets('A4: a configuration code fails the view', (tester) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..error('110200');
      await tester.pump();

      expect(failed(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('A4: a script load error fails the view', (tester) async {
      await pump(tester);
      platform.controller.error('script');
      await tester.pump();

      expect(failed(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('A4: unsupported fails the view', (tester) async {
      await pump(tester);
      platform.controller.post({'type': 'unsupported'});
      await tester.pump();

      expect(failed(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('A4: a main-frame load error fails the view', (tester) async {
      await pump(tester);
      platform.controller.loadError();
      await tester.pump();

      expect(failed(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('A4: an HTTP 404 on the page fails the view', (tester) async {
      await pump(tester);
      platform.controller.httpError('$_origin/app-captcha/?sitekey=x', 404);
      await tester.pump();

      expect(failed(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('A4: no ready within 20 s fails the view', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 19));
      expect(failed(), findsNothing);

      await tester.pump(const Duration(seconds: 1));

      expect(failed(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('A4: ready cancels the watchdog', (tester) async {
      await pump(tester);
      platform.controller.ready();
      await tester.pump(const Duration(seconds: 30));

      expect(failed(), findsNothing);
      await unmount(tester);
    });

    testWidgets('A4: an invalid web app URL fails the view and reports once', (
      tester,
    ) async {
      await pump(tester, webAppUrl: '');

      expect(failed(), findsOneWidget);
      expect(platform.controllers, isEmpty);
      expect(reporter.errors, [
        const AppError(ErrorCodes.captchaFailed, 'web app url'),
      ]);
      await unmount(tester);
    });

    testWidgets('A4: an exception while setting up the WebView fails', (
      tester,
    ) async {
      await pump(tester, using: FakeWebViewPlatform(failSetup: true));

      expect(failed(), findsOneWidget);
      expect(platform.controller.loads, isEmpty);
      await unmount(tester);
    });

    testWidgets('A4: a subresource HTTP error does not fail the view', (
      tester,
    ) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..httpError('https://challenges.cloudflare.com/cdn-cgi/x', 500)
        ..httpError('$_origin/favicon.ico', 404);
      await tester.pump();

      expect(failed(), findsNothing);
      await unmount(tester);
    });

    testWidgets('A4: an iframe load error does not fail the view', (
      tester,
    ) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..loadError(mainFrame: false);
      await tester.pump();

      expect(failed(), findsNothing);
      await unmount(tester);
    });
  });

  group('A4: recovery', () {
    testWidgets('A4: Try again loads attempt 2 and a later ready works', (
      tester,
    ) async {
      await pump(tester);
      platform.controller.loadError();
      await tester.pump();
      expect(failed(), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pump();

      expect(failed(), findsNothing);
      expect(platform.controller.loads, hasLength(2));
      expect(platform.controller.loads.last.queryParameters['attempt'], '2');

      platform.controller
        ..ready()
        ..token('tok-2');
      await tester.pump();
      expect(controller.token, 'tok-2');
      await unmount(tester);
    });

    testWidgets('A4: Try again restarts the watchdog', (tester) async {
      await pump(tester);
      platform.controller.loadError();
      await tester.pump();
      await tester.tap(find.text('Try again'));
      await tester.pump();

      await tester.pump(const Duration(seconds: 20));

      expect(failed(), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('A4: a late ready after the watchdog recovers', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 20));
      expect(failed(), findsOneWidget);

      platform.controller
        ..ready()
        ..token('tok-late');
      await tester.pump();

      expect(failed(), findsNothing);
      expect(webview(), findsOneWidget);
      expect(controller.token, 'tok-late');
      await unmount(tester);
    });

    testWidgets('A4: Try again after a setup failure sets up again', (
      tester,
    ) async {
      await pump(tester, using: FakeWebViewPlatform(failSetup: true));
      expect(failed(), findsOneWidget);

      platform = FakeWebViewPlatform()..install();
      await tester.tap(find.text('Try again'));
      await tester.pump();

      expect(failed(), findsNothing);
      expect(platform.controller.loads.single.queryParameters['attempt'], '2');
      await unmount(tester);
    });
  });

  group('A4: controller.reset()', () {
    testWidgets('A4: reset runs the page script when ready', (tester) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-1');
      await tester.pump();

      controller.reset();
      await tester.pump();

      expect(platform.controller.scripts, ['window.captchaReset()']);
      expect(controller.hasToken, isFalse);
      await unmount(tester);
    });

    testWidgets('A4: reset reloads with attempt 2 when the script throws', (
      tester,
    ) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..throwOnScript = true;
      await tester.pump();

      controller.reset();
      await tester.pump();

      expect(platform.controller.loads, hasLength(2));
      expect(platform.controller.loads.last.queryParameters['attempt'], '2');
      await unmount(tester);
    });

    testWidgets('A4: reset does nothing while loading', (tester) async {
      await pump(tester);

      controller.reset();
      await tester.pump();

      expect(platform.controller.scripts, isEmpty);
      expect(platform.controller.loads, hasLength(1));
      await unmount(tester);
    });

    testWidgets('A4: reset does nothing when failed', (tester) async {
      await pump(tester);
      platform.controller.loadError();
      await tester.pump();

      controller.reset();
      await tester.pump();

      expect(platform.controller.scripts, isEmpty);
      expect(platform.controller.loads, hasLength(1));
      await unmount(tester);
    });
  });

  group('A4: app resume', () {
    Future<void> resume(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    }

    testWidgets('A4: a token 299 s old is kept', (tester) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-1');
      await tester.pump();

      clock = clock.add(const Duration(seconds: 299));
      await resume(tester);

      expect(controller.token, 'tok-1');
      expect(platform.controller.scripts, isEmpty);
      await unmount(tester);
    });

    testWidgets('A4: a token 300 s old is reset', (tester) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-1');
      await tester.pump();

      clock = clock.add(const Duration(seconds: 300));
      await resume(tester);

      expect(controller.hasToken, isFalse);
      expect(platform.controller.scripts, ['window.captchaReset()']);
      await unmount(tester);
    });

    testWidgets('A4: resume without a token does nothing', (tester) async {
      await pump(tester);
      platform.controller.ready();
      await tester.pump();

      clock = clock.add(const Duration(seconds: 900));
      await resume(tester);

      expect(platform.controller.scripts, isEmpty);
      await unmount(tester);
    });
  });

  group('A4: navigation rule', () {
    Future<NavigationDecision> go(
      WidgetTester tester,
      String url, {
      bool mainFrame = true,
    }) async {
      final decision = await platform.controller.navigate(
        url,
        mainFrame: mainFrame,
      );
      await tester.pump();
      return decision;
    }

    testWidgets('A4: the page itself and about:blank are allowed', (
      tester,
    ) async {
      await pump(tester);

      expect(
        await go(tester, '$_origin/app-captcha/?sitekey=$_key&attempt=2'),
        NavigationDecision.navigate,
      );
      expect(await go(tester, 'about:blank'), NavigationDecision.navigate);
      expect(opened, isEmpty);
      await unmount(tester);
    });

    testWidgets('A4: iframes are allowed', (tester) async {
      await pump(tester);

      expect(
        await go(
          tester,
          'https://challenges.cloudflare.com/cdn-cgi/challenge-platform/h/b',
          mainFrame: false,
        ),
        NavigationDecision.navigate,
      );
      await unmount(tester);
    });

    testWidgets('A4: cloudflare.com links are blocked and open outside', (
      tester,
    ) async {
      await pump(tester);

      expect(
        await go(tester, 'https://www.cloudflare.com/privacypolicy/'),
        NavigationDecision.prevent,
      );
      expect(
        await go(tester, 'https://cloudflare.com/'),
        NavigationDecision.prevent,
      );
      expect(opened.map((u) => u.host), [
        'www.cloudflare.com',
        'cloudflare.com',
      ]);
      await unmount(tester);
    });

    testWidgets('A4: other URLs are blocked and not opened', (tester) async {
      await pump(tester);

      for (final url in [
        'http://www.cloudflare.com/privacypolicy/',
        'https://cloudflare.com.evil.test/',
        'https://evilcloudflare.com/',
        'https://example.com/',
        '$_origin/other/',
        'https://sat-staging.pages.dev:8443/app-captcha/',
        'http://sat-staging.pages.dev/app-captcha/',
        'intent://x#Intent;end',
      ]) {
        expect(
          await go(tester, url),
          NavigationDecision.prevent,
          reason: url,
        );
      }
      expect(opened, isEmpty);
      await unmount(tester);
    });
  });

  group('A4: reporting', () {
    testWidgets('A4: a configuration code is reported once, code only', (
      tester,
    ) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..token('tok-secret')
        ..error('110200');
      await tester.pump();
      // The view is failed; a repeat from the page must not report again.
      platform.controller.error('110200');
      await tester.pump();

      expect(reporter.errors, [
        const AppError(ErrorCodes.captchaFailed, '110200'),
      ]);
      expect(
        reporter.errors.map((e) => e.toString()).join(),
        isNot(contains('tok-secret')),
      );
      await unmount(tester);
    });

    testWidgets('A4: 200100 and transient codes are not reported', (
      tester,
    ) async {
      await pump(tester);
      platform.controller
        ..ready()
        ..error('110600')
        ..error('200100');
      await tester.pump();

      expect(failed(), findsOneWidget);
      expect(reporter.errors, isEmpty);
      await unmount(tester);
    });
  });

  group('A4: dispose', () {
    testWidgets('A4: dispose unbinds, loads about:blank and ignores messages', (
      tester,
    ) async {
      await pump(tester);
      platform.controller.ready();
      await tester.pump();
      final web = platform.controller;

      await unmount(tester);

      expect(web.loads.last.toString(), 'about:blank');
      web.token('tok-late');
      expect(controller.hasToken, isFalse);
      controller.reset();
      expect(web.scripts, isEmpty);
    });
  });
}
