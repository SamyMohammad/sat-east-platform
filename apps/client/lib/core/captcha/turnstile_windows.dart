import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_win_floating/webview_win_floating.dart';

// The Windows side of the Turnstile WebView (SEC-13, AUTH-04): WebView2 through
// `webview_win_floating`. Kept apart so the shared widget stays readable.

/// WebView2's user data folder: under the app support folder
/// (`%APPDATA%\Elmenshawy\<ProductName>`, docs/setup/windows.md). Its default,
/// next to the exe, is read-only once the app is installed from the MSIX
/// package.
Future<String> webView2DataFolder() async {
  final support = await getApplicationSupportDirectory();
  return '${support.path}${Platform.pathSeparator}webview2';
}

/// A controller whose WebView2 profile lives in [dataFolder].
WebViewController newWindowsController(String dataFolder) =>
    WebViewController.fromPlatformCreationParams(
      WindowsWebViewControllerCreationParams(userDataFolder: dataFolder),
    );

/// The plugin paints the WebView with an opaque colour (it forces alpha 255,
/// and a zero colour crashes the runner), so it takes the surface the captcha
/// sits on.
Color windowsWebViewBackground(BuildContext context) {
  final surface =
      Material.maybeOf(context)?.color ?? Theme.of(context).colorScheme.surface;
  return surface.withValues(alpha: 1);
}

/// Frees the native WebView window. The plugin only does it when the
/// controller is collected, so the widget does it when it lets go.
typedef WindowsWebViewCloser = Future<void> Function(WebViewController web);

Future<void> closeWindowsWebView(WebViewController web) async {
  final platform = web.platform;
  if (platform is! WindowsPlatformWebViewController) return;
  try {
    await platform.controller.dispose();
  } on Object {
    // The native WebView never started; there is nothing left to close.
  }
}

/// Shows or hides the native WebView window (Windows).
typedef WindowsWebViewVisibility =
    Future<void> Function(WebViewController web, {required bool visible});

Future<void> setWindowsWebViewVisible(
  WebViewController web, {
  required bool visible,
}) async {
  final platform = web.platform;
  if (platform is! WindowsPlatformWebViewController) return;
  try {
    await platform.controller.setVisibility(visible);
  } on Object {
    // The native WebView is gone or never started; nothing to show or hide.
  }
}

/// Keeps the native WebView window where its Flutter box is, and only while
/// that box can really be seen. The WebView is a native child window above all
/// Flutter widgets: it is not clipped by a scroll view and no dialog, menu or
/// scrim is drawn over it.
///
/// - The plugin places the window only when its own layout runs or its nearest
///   scrollable moves. A window resize, or a banner that grows above it, can
///   move the box without either. This checks the position after every paint
///   and every window metrics change (a cached layer can move without a
///   repaint) and, when it moved, gives the plugin's wrapper a slightly
///   different height, which makes it place the window again. The change is far
///   below a device pixel.
/// - [onVisibleChanged] gets false while the box is not entirely inside its
///   scroll view, or while another route (a dialog, a menu) covers the page.
class WindowsBoundsSync extends StatefulWidget {
  const WindowsBoundsSync({
    required this.child,
    required this.onVisibleChanged,
    super.key,
  });

  final Widget child;
  final ValueChanged<bool> onVisibleChanged;

  @override
  State<WindowsBoundsSync> createState() => _WindowsBoundsSyncState();
}

class _WindowsBoundsSyncState extends State<WindowsBoundsSync>
    with WidgetsBindingObserver {
  static const _nudge = 0.001;
  bool _flip = false;
  Offset? _last;
  bool _checking = false;
  bool _visible = true;
  bool _routeCurrent = true;
  ScrollPosition? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_checkAfterFrame);
      _position = position?..addListener(_checkAfterFrame);
    }
    _checkAfterFrame();
  }

  @override
  void dispose() {
    _position?.removeListener(_checkAfterFrame);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => _checkAfterFrame();

  void _checkAfterFrame() {
    if (_checking) return;
    _checking = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _checking = false;
        _check();
      })
      ..scheduleFrame();
  }

  bool _insideScrollView(RenderBox box, Offset at) {
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (viewport is! RenderBox || !viewport.attached || !viewport.hasSize) {
      return true;
    }
    final view = (viewport.localToGlobal(Offset.zero) & viewport.size).inflate(
      0.5,
    );
    return view.contains(at) &&
        view.contains(at + box.size.bottomRight(Offset.zero));
  }

  void _check() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final at = box.localToGlobal(Offset.zero);
    final before = _last;
    _last = at;
    if (before != null && before != at) setState(() => _flip = !_flip);
    final visible = _routeCurrent && _insideScrollView(box, at);
    if (visible != _visible) {
      _visible = visible;
      widget.onVisibleChanged(visible);
    }
  }

  @override
  Widget build(BuildContext context) => _PaintWatcher(
    onPaint: _checkAfterFrame,
    child: Padding(
      padding: EdgeInsets.only(bottom: _flip ? _nudge : 0),
      child: widget.child,
    ),
  );
}

class _PaintWatcher extends SingleChildRenderObjectWidget {
  const _PaintWatcher({required this.onPaint, super.child});

  final VoidCallback onPaint;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPaintWatcher(onPaint);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPaintWatcher renderObject,
  ) => renderObject.onPaint = onPaint;
}

class _RenderPaintWatcher extends RenderProxyBox {
  _RenderPaintWatcher(this.onPaint);

  VoidCallback onPaint;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPaint();
  }
}
