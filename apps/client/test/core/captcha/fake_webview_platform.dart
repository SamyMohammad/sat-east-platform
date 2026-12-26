import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// A WebView platform for widget tests: records what the app asks of the
/// WebView and lets the test play the page and the network.
class FakeWebViewPlatform extends WebViewPlatform {
  FakeWebViewPlatform({this.failSetup = false, this.hangSetup = false});

  /// Makes `setJavaScriptMode` throw, as a broken plugin would.
  final bool failSetup;

  /// Makes `setJavaScriptMode` never complete, as a plugin does when the
  /// WebView2 runtime is missing (its create call never answers).
  final bool hangSetup;

  final List<FakeWebViewController> controllers = [];

  FakeWebViewController get controller => controllers.last;

  /// Installs this platform; call from `setUp`.
  void install() => WebViewPlatform.instance = this;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) {
    final c = FakeWebViewController(
      params,
      failSetup: failSetup,
      hangSetup: hangSetup,
    );
    controllers.add(c);
    return c;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => FakeNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => FakeWebViewWidget(params);
}

class FakeWebViewController extends PlatformWebViewController {
  FakeWebViewController(
    super.params, {
    this.failSetup = false,
    this.hangSetup = false,
  }) : super.implementation();

  final bool failSetup;
  final bool hangSetup;

  /// The colours passed to `setBackgroundColor`.
  final List<Color> backgrounds = [];

  /// Ordered record of setup and load calls.
  final List<String> log = [];
  final List<Uri> loads = [];
  final List<String> scripts = [];
  final Map<String, void Function(JavaScriptMessage)> channels = {};
  FakeNavigationDelegate? delegate;

  /// When set, `runJavaScript` throws.
  bool throwOnScript = false;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {
    if (failSetup) throw StateError('webview unavailable');
    if (hangSetup) return Completer<void>().future;
    log.add('javascript:${javaScriptMode.name}');
  }

  @override
  Future<void> setBackgroundColor(Color color) async {
    log.add('background');
    backgrounds.add(color);
  }

  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) async {
    log.add('channel:${params.name}');
    channels[params.name] = params.onMessageReceived;
  }

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {
    log.add('delegate');
    delegate = handler as FakeNavigationDelegate;
  }

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    log.add('load');
    loads.add(params.uri);
  }

  @override
  Future<void> runJavaScript(String javaScript) async {
    scripts.add(javaScript);
    if (throwOnScript) throw StateError('script failed');
  }

  // ---- test helpers --------------------------------------------------

  /// The page posts [message] on the `CaptchaBridge` channel.
  void post(Object message) => channels['CaptchaBridge']!(
    JavaScriptMessage(
      message: message is String ? message : jsonEncode(message),
    ),
  );

  void ready() => post({'type': 'ready'});
  void token(String token) => post({'type': 'token', 'token': token});
  void expired() => post({'type': 'expired'});
  void error(String code) => post({'type': 'error', 'code': code});

  /// Asks the app's navigation rule about [url].
  Future<NavigationDecision> navigate(String url, {bool mainFrame = true}) =>
      Future.value(
        delegate!.onNavigationRequest!(
          NavigationRequest(url: url, isMainFrame: mainFrame),
        ),
      );

  void loadError({bool? mainFrame = true}) => delegate!.onWebResourceError!(
    WebResourceError(
      errorCode: -2,
      description: 'net::ERR_INTERNET_DISCONNECTED',
      isForMainFrame: mainFrame,
    ),
  );

  void httpError(String url, int status) => delegate!.onHttpError!(
    HttpResponseError(
      request: WebResourceRequest(uri: Uri.parse(url)),
      response: WebResourceResponse(uri: Uri.parse(url), statusCode: status),
    ),
  );
}

class FakeNavigationDelegate extends PlatformNavigationDelegate {
  FakeNavigationDelegate(super.params) : super.implementation();

  NavigationRequestCallback? onNavigationRequest;
  PageEventCallback? onPageFinished;
  WebResourceErrorCallback? onWebResourceError;
  HttpResponseErrorCallback? onHttpError;

  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback callback,
  ) async {
    onNavigationRequest = callback;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {
    onPageFinished = callback;
  }

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async {
    onWebResourceError = callback;
  }

  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback callback) async {
    onHttpError = callback;
  }
}

class FakeWebViewWidget extends PlatformWebViewWidget {
  FakeWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(key: ValueKey('fake-webview'));
}
