import 'package:sat_east_client/core/env/env.dart';

/// Pages of the web app, which routes by URL fragment. Null when
/// `WEB_APP_URL` is not set.
class WebAppLinks {
  WebAppLinks([String? webAppUrl])
    : _base = (webAppUrl ?? Env.webAppUrl).replaceFirst(RegExp(r'/+$'), '');

  final String _base;

  Uri? get home => _base.isEmpty ? null : Uri.tryParse(_base);

  /// [route] is a path of `AppRoutes`, e.g. `/forgot-password`.
  Uri? page(String route) =>
      _base.isEmpty ? null : Uri.tryParse('$_base/#$route');
}
