import 'dart:async';

import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';

/// Browser signals to capture state, kept free of `package:web` so it runs
/// in plain VM tests. `web_secure_screen_web.dart` feeds it DOM events.
final class WebCaptureLogic {
  final _events = StreamController<CaptureEvent>.broadcast(sync: true);
  final _obscured = StreamController<bool>.broadcast(sync: true);
  bool _blurred = false;
  bool _hidden = false;
  bool _published = false;

  Stream<CaptureEvent> get captureEvents => _events.stream;
  Stream<bool> get obscured => _obscured.stream;

  /// Window lost focus. [frameFocused] is true when an iframe took focus
  /// (a click inside an embedded tool fires `blur` on the window); that is
  /// not leaving the page, so it is ignored.
  void onBlur({required bool frameFocused}) {
    if (frameFocused) return;
    _blurred = true;
    _publish();
  }

  void onFocus() {
    _blurred = false;
    _publish();
  }

  void onVisibilityChange({required bool hidden}) {
    _hidden = hidden;
    _publish();
  }

  /// Returns true when [key] (a `KeyboardEvent.key`) is PrintScreen.
  bool onKeyUp(String key) {
    if (key != 'PrintScreen') return false;
    _events.add(const CaptureEvent(CaptureKind.printscreen));
    return true;
  }

  /// Forgets focus state when protection is switched off.
  void reset() {
    _blurred = false;
    _hidden = false;
    _publish();
  }

  Future<void> dispose() async {
    await _events.close();
    await _obscured.close();
  }

  void _publish() {
    final value = _blurred || _hidden;
    if (value == _published) return;
    _published = value;
    _obscured.add(value);
  }
}
