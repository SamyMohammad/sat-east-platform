import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  final html = _read('web/app-captcha/index.html');
  final js = _read('web/app-captcha/app-captcha.js');
  final headers = _read('web/_headers');

  group('A4: hosted captcha page', () {
    test('A4: the page has no inline script body and no on* attribute', () {
      final scripts = RegExp(
        r'<script\b([^>]*)>(.*?)</script>',
        dotAll: true,
      ).allMatches(html);
      expect(scripts, isNotEmpty);
      for (final m in scripts) {
        expect(m.group(1), contains('src='));
        expect(m.group(2)!.trim(), isEmpty);
      }
      expect(
        RegExp(r'\son[a-z]+\s*=', caseSensitive: false).hasMatch(html),
        isFalse,
      );
    });

    test('A4: every script URL is same-origin or Cloudflare', () {
      final urls = <String>[
        ...RegExp(
          r'''<script[^>]*\ssrc=["']([^"']+)["']''',
        ).allMatches(html).map((m) => m.group(1)!),
        ...RegExp(
          r'''https?://[^\s'"`)]+''',
        ).allMatches(js).map((m) => m.group(0)!),
      ];
      expect(urls, isNotEmpty);
      for (final u in urls) {
        final ok =
            !u.contains('://') ||
            u.startsWith('https://challenges.cloudflare.com/');
        expect(ok, isTrue, reason: u);
      }
    });

    test('A4: the page script speaks the whole bridge contract', () {
      expect(js, contains('CaptchaBridge'));
      expect(js, contains('captchaReset'));
      for (final needle in [
        'ready',
        'token',
        'expired',
        'error',
        'unsupported',
        'sitekey',
        'script',
        'render',
      ]) {
        expect(js, contains("'$needle'"), reason: needle);
      }
      expect(js, isNot(contains('console.')));
    });

    test('SEC-13: the page finds the bridge as a window property or a global '
        'const (WebView2 declares it as a const)', () {
      expect(js, contains('window.CaptchaBridge'));
      expect(js, contains("typeof CaptchaBridge !== 'undefined'"));
    });

    test('A4: the page is a transparent, non-scrolling, noindex shell', () {
      expect(html, contains('lang="en"'));
      expect(html, contains('noindex'));
      expect(html, contains('width=device-width, initial-scale=1'));
      expect(html, contains('id="widget"'));
    });

    test('A4: _headers has a no-cache block and keeps the Turnstile CSP', () {
      expect(
        RegExp(
          r'^/app-captcha/\*\s*\n\s+Cache-Control: no-cache',
          multiLine: true,
        ).hasMatch(headers),
        isTrue,
      );
      final csp = headers
          .split('\n')
          .firstWhere((l) => l.contains('Content-Security-Policy:'));
      for (final d in ['script-src', 'connect-src', 'frame-src']) {
        final part = csp.split(';').firstWhere((p) => p.trim().startsWith(d));
        expect(part, contains('https://challenges.cloudflare.com'), reason: d);
      }
    });
  });
}
