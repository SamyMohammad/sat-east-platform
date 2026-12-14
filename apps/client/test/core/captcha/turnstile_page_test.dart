import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/captcha/turnstile_page.dart';

void main() {
  group('A4: TurnstileMessage.parse', () {
    test('A4: ready, expired and unsupported', () {
      expect(TurnstileMessage.parse('{"type":"ready"}'), isA<TurnstileReady>());
      expect(
        TurnstileMessage.parse('{"type":"expired"}'),
        isA<TurnstileExpired>(),
      );
      expect(
        TurnstileMessage.parse('{"type":"unsupported"}'),
        isA<TurnstileUnsupported>(),
      );
    });

    test('A4: token carries the token', () {
      final m = TurnstileMessage.parse('{"type":"token","token":"abc.def"}');
      expect(m, isA<TurnstileToken>());
      expect((m! as TurnstileToken).token, 'abc.def');
    });

    test('A4: error carries the code', () {
      final m = TurnstileMessage.parse('{"type":"error","code":"110200"}');
      expect((m! as TurnstileError).code, '110200');
    });

    test('A4: an error without a code still parses', () {
      final m = TurnstileMessage.parse('{"type":"error"}');
      expect(m, isA<TurnstileError>());
      expect((m! as TurnstileError).code, '');
    });

    test('A4: malformed input returns null', () {
      for (final raw in [
        'not json',
        '',
        '[]',
        '"ready"',
        '42',
        'null',
        '{"type":"nope"}',
        '{"type":5}',
        '{}',
        '{"type":"token"}',
        '{"type":"token","token":""}',
        '{"type":"token","token":5}',
        '{"type":"token","token":null}',
      ]) {
        expect(TurnstileMessage.parse(raw), isNull, reason: raw);
      }
    });

    test('A4: TurnstileToken.toString never contains the token', () {
      const token = TurnstileToken('super-secret-token');
      expect(token.toString(), isNot(contains('super-secret-token')));
    });
  });

  group('A4: TurnstileError classification', () {
    const configuration = [
      '110100',
      '110110',
      '110200',
      '400020',
      '400021',
      '400070',
      'sitekey',
    ];
    test('A4: configuration codes are configuration and fatal', () {
      for (final c in configuration) {
        final e = TurnstileError(c);
        expect(e.isConfiguration, isTrue, reason: c);
        expect(e.isFatal, isTrue, reason: c);
      }
    });

    test('A4: script, render and 200100 are fatal, not configuration', () {
      for (final c in ['script', 'render', '200100']) {
        final e = TurnstileError(c);
        expect(e.isFatal, isTrue, reason: c);
        expect(e.isConfiguration, isFalse, reason: c);
      }
    });

    test('A4: transient codes are neither', () {
      for (final c in ['110600', '110620', '200500', '300030', '600010', '']) {
        final e = TurnstileError(c);
        expect(e.isFatal, isFalse, reason: c);
        expect(e.isConfiguration, isFalse, reason: c);
      }
    });
  });

  group('A4: captchaPageUri', () {
    Uri? build({
      String url = 'https://sat-staging.pages.dev',
      String key = '1x00000000000000000000AA',
      bool dark = false,
      int attempt = 1,
      bool allowLocalHttp = false,
    }) => captchaPageUri(
      webAppUrl: url,
      siteKey: key,
      dark: dark,
      attempt: attempt,
      allowLocalHttp: allowLocalHttp,
    );

    test('A4: https builds the page URL with key, theme and attempt', () {
      final u = build(dark: true, attempt: 3)!;
      expect(u.scheme, 'https');
      expect(u.host, 'sat-staging.pages.dev');
      expect(u.path, '/app-captcha/');
      expect(u.queryParameters, {
        'sitekey': '1x00000000000000000000AA',
        'theme': 'dark',
        'attempt': '3',
      });
    });

    test('A4: light theme', () {
      expect(build()!.queryParameters['theme'], 'light');
    });

    test('A4: a trailing slash gives exactly /app-captcha/', () {
      expect(
        build(url: 'https://sat-staging.pages.dev/')!.path,
        '/app-captcha/',
      );
    });

    test('A4: empty, relative and hostless URLs are rejected', () {
      expect(build(url: ''), isNull);
      expect(build(url: 'sat-staging.pages.dev'), isNull);
      expect(build(url: 'https://'), isNull);
    });

    test('A4: http on a remote host is rejected, even with the flag', () {
      expect(build(url: 'http://example.com'), isNull);
      expect(build(url: 'http://example.com', allowLocalHttp: true), isNull);
    });

    test('A4: http on localhost only with the flag', () {
      expect(build(url: 'http://localhost:8080'), isNull);
      final u = build(url: 'http://localhost:8080', allowLocalHttp: true)!;
      expect(u.port, 8080);
      expect(
        build(url: 'http://127.0.0.1:8080', allowLocalHttp: true),
        isNotNull,
      );
    });

    test('A4: other schemes are rejected', () {
      expect(build(url: 'ftp://example.com'), isNull);
      expect(build(url: 'javascript:alert(1)'), isNull);
    });

    test('A4: the attempt changes the URL', () {
      expect(build(), isNot(build(attempt: 2)));
    });

    test('A4: the key is encoded', () {
      final u = build(key: 'a b&c=d')!;
      expect(u.queryParameters['sitekey'], 'a b&c=d');
      expect(u.query, isNot(contains('&c=d')));
    });
  });
}
