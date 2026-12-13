import 'dart:convert';

import 'package:flutter/foundation.dart';

/// A message from the hosted captcha page (`web/app-captcha/app-captcha.js`),
/// one JSON string per message over the `CaptchaBridge` channel.
sealed class TurnstileMessage {
  const TurnstileMessage();

  /// Null for bad JSON, a non-object, an unknown type, or an empty or
  /// non-string token.
  static TurnstileMessage? parse(String raw) {
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    switch (json['type']) {
      case 'ready':
        return const TurnstileReady();
      case 'expired':
        return const TurnstileExpired();
      case 'unsupported':
        return const TurnstileUnsupported();
      case 'token':
        final token = json['token'];
        if (token is! String || token.isEmpty) return null;
        return TurnstileToken(token);
      case 'error':
        final code = json['code'];
        return TurnstileError(code is String ? code : '');
      default:
        return null;
    }
  }
}

class TurnstileReady extends TurnstileMessage {
  const TurnstileReady();
}

class TurnstileToken extends TurnstileMessage {
  const TurnstileToken(this.token);

  final String token;

  /// The token is a credential: never let it reach a log or a report.
  @override
  String toString() => 'TurnstileToken(<redacted>)';
}

class TurnstileExpired extends TurnstileMessage {
  const TurnstileExpired();
}

class TurnstileUnsupported extends TurnstileMessage {
  const TurnstileUnsupported();
}

class TurnstileError extends TurnstileMessage {
  const TurnstileError(this.code);

  /// A Turnstile error code, or `script` / `render` / `sitekey`.
  final String code;

  static const _configurationCodes = {
    '110100',
    '110110',
    '110200',
    '400020',
    '400021',
    '400070',
    'sitekey',
  };

  /// Retrying cannot help: the widget or key is set up wrong.
  bool get isConfiguration => _configurationCodes.contains(code);

  /// The widget cannot recover on its own, so the view shows the failed row.
  /// `200100` (wrong clock or cached challenge) is not retried by Turnstile.
  bool get isFatal =>
      isConfiguration ||
      code == 'script' ||
      code == 'render' ||
      code == '200100';

  @override
  String toString() => 'TurnstileError($code)';
}

const _pagePath = '/app-captcha/';

/// The hosted page's URL, or null when [webAppUrl] is not a usable origin.
/// Site key and theme travel in the query string (not a fragment), with an
/// attempt counter so a retry is a real navigation.
Uri? captchaPageUri({
  required String webAppUrl,
  required String siteKey,
  required bool dark,
  required int attempt,
  bool allowLocalHttp = kDebugMode,
}) {
  final base = Uri.tryParse(webAppUrl);
  if (base == null || base.host.isEmpty) return null;
  final isLocal = base.host == 'localhost' || base.host == '127.0.0.1';
  final schemeOk =
      base.scheme == 'https' ||
      (base.scheme == 'http' && allowLocalHttp && isLocal);
  if (!schemeOk) return null;
  return Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: _pagePath,
    queryParameters: {
      'sitekey': siteKey,
      'theme': dark ? 'dark' : 'light',
      'attempt': '$attempt',
    },
  );
}
