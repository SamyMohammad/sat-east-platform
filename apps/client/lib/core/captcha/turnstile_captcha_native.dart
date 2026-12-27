import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/captcha/captcha_load_failed.dart';
import 'package:sat_east_client/core/captcha/turnstile_page.dart';
import 'package:sat_east_client/core/captcha/turnstile_windows.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/links/external_link_launcher.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Empty site key, or a platform without the WebView plugin → captcha off.
/// Otherwise the Turnstile challenge runs in a WebView on the page hosted by
/// the web app (`<webAppUrl>/app-captcha/`), so Turnstile sees the web app's
/// own hostname. Windows uses WebView2 through `webview_win_floating`; with a
/// site key set it is never replaced by [NoCaptcha] (SEC-13, AUTH-04).
Captcha createCaptcha(
  String siteKey, {
  String webAppUrl = '',
  ErrorReporter reporter = const NoopErrorReporter(),
  ExternalLinkLauncher openLink = launchExternalLink,
}) {
  final supported =
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.windows;
  if (siteKey.isEmpty || !supported) return const NoCaptcha();
  return TurnstileWebViewCaptcha(
    siteKey: siteKey,
    webAppUrl: webAppUrl,
    reporter: reporter,
    openLink: openLink,
  );
}

class TurnstileWebViewCaptcha implements Captcha {
  const TurnstileWebViewCaptcha({
    required this.siteKey,
    required this.webAppUrl,
    this.reporter = const NoopErrorReporter(),
    this.openLink = launchExternalLink,
    this.now = DateTime.now,
    this.windowsDataFolder = webView2DataFolder,
    this.closeWindowsView = closeWindowsWebView,
    this.windowsVisibility = setWindowsWebViewVisible,
  });

  final String siteKey;
  final String webAppUrl;
  final ErrorReporter reporter;
  final ExternalLinkLauncher openLink;
  final DateTime Function() now;

  /// Where WebView2 keeps its profile on Windows.
  final Future<String> Function() windowsDataFolder;

  /// Frees the native WebView on Windows.
  final WindowsWebViewCloser closeWindowsView;

  /// Shows or hides the native WebView on Windows.
  final WindowsWebViewVisibility windowsVisibility;

  @override
  bool get enabled => true;

  @override
  Widget buildView(CaptchaController controller) =>
      _TurnstileWebView(captcha: this, controller: controller);
}

class _TurnstileWebView extends StatefulWidget {
  const _TurnstileWebView({required this.captcha, required this.controller});

  final TurnstileWebViewCaptcha captcha;
  final CaptchaController controller;

  @override
  State<_TurnstileWebView> createState() => _TurnstileWebViewState();
}

enum _Load { loading, ready, failed }

class _TurnstileWebViewState extends State<_TurnstileWebView>
    with WidgetsBindingObserver {
  // Turnstile's "normal" widget size.
  static const _width = 300.0;
  static const _height = 65.0;
  static const _watchdog = Duration(seconds: 20);
  // A Turnstile token lives 300 s.
  static const _tokenLife = Duration(seconds: 300);
  static const _bridge = 'CaptchaBridge';

  _Load _load = _Load.loading;
  WebViewController? _web;
  bool _configured = false;
  bool _started = false;
  bool _reported = false;
  int _attempt = 1;
  Uri? _pageUri;
  DateTime? _tokenAt;
  Timer? _watchdogTimer;

  bool get _isWindows => defaultTargetPlatform == TargetPlatform.windows;

  TurnstileWebViewCaptcha get _captcha => widget.captcha;
  CaptchaController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller
      ..bindView(_reset)
      ..initStatus(CaptchaStatus.loading);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Needs Theme, so it starts here, once.
    if (_started) return;
    _started = true;
    unawaited(_start());
  }

  Uri? _buildUri() => captchaPageUri(
    webAppUrl: _captcha.webAppUrl,
    siteKey: _captcha.siteKey,
    dark: Theme.of(context).brightness == Brightness.dark,
    attempt: _attempt,
  );

  Future<void> _start() async {
    final uri = _buildUri();
    if (uri == null) {
      _report('web app url');
      _load = _Load.failed;
      _controller.initStatus(CaptchaStatus.failed);
      return;
    }
    _pageUri = uri;
    final background = _isWindows
        ? windowsWebViewBackground(context)
        : Colors.transparent;
    _armWatchdog();
    try {
      final web = _isWindows
          ? newWindowsController(await _captcha.windowsDataFolder())
          : WebViewController();
      if (!mounted) {
        _discard(web);
        return;
      }
      _web = web;
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setBackgroundColor(background);
      final platform = web.platform;
      if (platform is AndroidWebViewController) {
        // Cloudflare's mobile guide: the challenge needs third-party cookies.
        await AndroidWebViewCookieManager(
          const PlatformWebViewCookieManagerCreationParams(),
        ).setAcceptThirdPartyCookies(platform, true);
      }
      await web.addJavaScriptChannel(_bridge, onMessageReceived: _onMessage);
      await web.setNavigationDelegate(
        NavigationDelegate(
          // webview_win_floating only reports an HTTP error while a page
          // finished callback is set.
          onPageFinished: _isWindows ? (_) {} : null,
          onNavigationRequest: _onNavigationRequest,
          onWebResourceError: _onWebResourceError,
          onHttpError: _onHttpError,
        ),
      );
      if (!mounted) return;
      _configured = true;
      await web.loadRequest(uri);
    } on Object {
      if (mounted) _fail();
    }
  }

  /// Windows: the native WebView window goes with its controller.
  Future<void> _closeNative(WebViewController web) =>
      _captcha.closeWindowsView(web);

  /// Lets go of a controller that will not be used again.
  void _discard(WebViewController? web) {
    if (web != null && _isWindows) unawaited(_closeNative(web));
  }

  void _armWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer(_watchdog, () {
      if (mounted && _load == _Load.loading) _fail();
    });
  }

  void _fail() {
    _watchdogTimer?.cancel();
    _tokenAt = null;
    _controller.setToken(null);
    // A view that fails as it is built must not notify mid-build.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _controller.initStatus(CaptchaStatus.failed);
    } else {
      _controller.setStatus(CaptchaStatus.failed);
    }
    setState(() => _load = _Load.failed);
  }

  void _report(String detail) {
    if (_reported) return;
    _reported = true;
    unawaited(
      _captcha.reporter.captureError(
        AppError(ErrorCodes.captchaFailed, detail),
        null,
        hint: 'turnstile webview',
      ),
    );
  }

  void _onMessage(JavaScriptMessage message) {
    if (!mounted) return;
    final parsed = TurnstileMessage.parse(message.message);
    if (parsed == null) return;
    // A late `ready` heals a watchdog failure on a slow network.
    if (parsed is TurnstileReady) {
      _watchdogTimer?.cancel();
      if (_load != _Load.ready) setState(() => _load = _Load.ready);
      _controller.setStatus(CaptchaStatus.idle);
      return;
    }
    if (_load == _Load.failed) return;
    switch (parsed) {
      case TurnstileReady():
        break;
      case TurnstileToken(:final token):
        _tokenAt = _captcha.now();
        _controller.setToken(token);
      case TurnstileExpired():
        _tokenAt = null;
        _controller.setToken(null);
      case TurnstileError(:final isFatal, :final isConfiguration, :final code):
        if (isFatal) {
          if (isConfiguration) _report(code);
          _fail();
        } else {
          _tokenAt = null;
          _controller
            ..setToken(null)
            ..setStatus(CaptchaStatus.failed);
        }
      case TurnstileUnsupported():
        _fail();
    }
  }

  FutureOr<NavigationDecision> _onNavigationRequest(NavigationRequest request) {
    // On Windows an iframe never asks, and a request that is not the main
    // frame is a new window (a link with target=_blank): never load it here.
    final newWindow = _isWindows && !request.isMainFrame;
    // Turnstile's own iframes.
    if (!request.isMainFrame && !newWindow) return NavigationDecision.navigate;
    if (!newWindow && request.url == 'about:blank') {
      return NavigationDecision.navigate;
    }
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    final page = _pageUri;
    if (!newWindow &&
        page != null &&
        uri.scheme == page.scheme &&
        uri.host == page.host &&
        uri.port == page.port &&
        uri.path == page.path) {
      return NavigationDecision.navigate;
    }
    // The widget's Privacy and Help links leave the app.
    final host = uri.host;
    if (uri.scheme == 'https' &&
        (host == 'cloudflare.com' || host.endsWith('.cloudflare.com'))) {
      unawaited(_captcha.openLink(uri));
    }
    return NavigationDecision.prevent;
  }

  void _onWebResourceError(WebResourceError error) {
    if (!mounted) return;
    if (error.isForMainFrame != false) _fail();
  }

  void _onHttpError(HttpResponseError error) {
    if (!mounted) return;
    final status = error.response?.statusCode ?? 0;
    if (status >= 400 && error.request?.uri.path == _pageUri?.path) _fail();
  }

  /// Bound to the controller: tokens are single-use, so a reset re-runs the
  /// challenge.
  void _reset() {
    _tokenAt = null;
    if (_load != _Load.ready) return;
    unawaited(_resetPage());
  }

  Future<void> _resetPage() async {
    final web = _web;
    if (web == null) return;
    try {
      await web.runJavaScript('window.captchaReset()');
    } on Object {
      if (mounted) await _reload();
    }
  }

  void _retry() {
    if (_configured) {
      unawaited(_reload());
    } else {
      _discard(_web);
      _web = null;
      _attempt++;
      setState(() => _load = _Load.loading);
      _controller.setStatus(CaptchaStatus.loading);
      unawaited(_start());
    }
  }

  Future<void> _reload() async {
    final web = _web;
    _attempt++;
    final uri = _buildUri();
    if (web == null || uri == null) {
      _fail();
      return;
    }
    _pageUri = uri;
    setState(() => _load = _Load.loading);
    _controller.setStatus(CaptchaStatus.loading);
    _armWatchdog();
    try {
      await web.loadRequest(uri);
    } on Object {
      if (mounted) _fail();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final at = _tokenAt;
    // Timers can be suspended in the background, so `expired` may be late.
    if (at != null && _captcha.now().difference(at) >= _tokenLife) {
      _controller.reset();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watchdogTimer?.cancel();
    _controller.unbindView(_reset);
    // Stop the page refreshing tokens in the background.
    final web = _web;
    if (web != null && _isWindows) {
      _discard(web);
    } else if (web != null && _configured) {
      unawaited(
        web.loadRequest(Uri.parse('about:blank')).onError((_, _) {
          // The WebView is already gone; nothing left to stop.
        }),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_load == _Load.failed) return CaptchaLoadFailed(onRetry: _retry);
    final web = _web;
    final view = web == null ? null : WebViewWidget(controller: web);
    return SizedBox(
      width: _width,
      height: _height,
      child: _isWindows && web != null && view != null
          ? WindowsBoundsSync(
              onVisibleChanged: (visible) =>
                  unawaited(_captcha.windowsVisibility(web, visible: visible)),
              child: view,
            )
          : view,
    );
  }
}
