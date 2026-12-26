import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:sat_east_client/core/secure_screen/data/web_capture_logic.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';
import 'package:web/web.dart' as web;

const _protectedClass = 'capture-protected';

SecureScreen createWebSecureScreen() => _WebSecureScreen();

/// Browser deterrents: browsers cannot block capture, so this reports window
/// focus loss and PrintScreen, and clears the clipboard after PrintScreen.
final class _WebSecureScreen implements SecureScreen {
  final _logic = WebCaptureLogic();
  bool _enabled = false;

  late final JSFunction _onBlur = ((web.Event _) => _logic.onBlur(
    frameFocused: web.document.activeElement?.tagName == 'IFRAME',
  )).toJS;
  late final JSFunction _onFocus = ((web.Event _) => _logic.onFocus()).toJS;
  late final JSFunction _onVisibility =
      ((web.Event _) => _logic.onVisibilityChange(
        hidden: web.document.visibilityState == 'hidden',
      )).toJS;
  late final JSFunction _onKeyUp = ((web.KeyboardEvent event) {
    if (_logic.onKeyUp(event.key)) _clearClipboard();
  }).toJS;

  @override
  CapturePlatform get platform => CapturePlatform.web;

  @override
  bool get requiresConfirmation => false;

  @override
  Stream<CaptureEvent> get captureEvents => _logic.captureEvents;

  @override
  Stream<bool> get obscured => _logic.obscured;

  @override
  Future<void> enable() async {
    if (_enabled) return;
    _enabled = true;
    // Scopes the print-blanking CSS in index.html to protected sessions.
    web.document.documentElement?.classList.add(_protectedClass);
    web.window
      ..addEventListener('blur', _onBlur)
      ..addEventListener('focus', _onFocus)
      ..addEventListener('keyup', _onKeyUp);
    web.document.addEventListener('visibilitychange', _onVisibility);
    if (!web.document.hasFocus()) _logic.onBlur(frameFocused: false);
    _logic.onVisibilityChange(hidden: web.document.visibilityState == 'hidden');
  }

  @override
  Future<void> disable() async {
    if (!_enabled) return;
    _enabled = false;
    web.document.documentElement?.classList.remove(_protectedClass);
    web.window
      ..removeEventListener('blur', _onBlur)
      ..removeEventListener('focus', _onFocus)
      ..removeEventListener('keyup', _onKeyUp);
    web.document.removeEventListener('visibilitychange', _onVisibility);
    _logic.reset();
  }

  /// Best effort: browsers may refuse clipboard writes (focus, permission).
  void _clearClipboard() {
    unawaited(
      web.window.navigator.clipboard
          .writeText('')
          .toDart
          .then<void>(
            (_) {},
            onError: (Object error) =>
                debugPrint('Clipboard clear refused by the browser'),
          ),
    );
  }
}
