# fullscreen_window (vendored, Windows only)

A trimmed copy of [`fullscreen_window`](https://github.com/jakky1/fullscreen_window)
**1.2.2** (<https://pub.dev/packages/fullscreen_window/versions/1.2.2>). License:
Apache-2.0, see `LICENSE`.

Why it is vendored: `webview_win_floating` (the WebView2 backend used for the sign-in
captcha on Windows, SEC-13 / AUTH-04) depends on it. The upstream package declares
Android, iOS, web and Linux as plugin platforms too, which would add it to the
Android, iOS and web plugin lists for no use. This copy declares the `windows` platform
only, so `flutter pub get` registers it for Windows builds and nothing else. The app
picks it up through `dependency_overrides` in `apps/client/pubspec.yaml`.

## What was removed or changed against upstream 1.2.2

Removed: `linux/`, `test/`, `analysis_options.yaml`, the upstream `README.md`.

Changed: `pubspec.yaml`: `flutter.plugin.platforms` lists only `windows`. The
`version:` line is unchanged. Everything else (`lib/`, `windows/`) is byte-for-byte
upstream.

It is only called when a web page asks for HTML full screen, which the captcha page
never does.
