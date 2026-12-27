import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The runner did not say whether the window is in full screen.
final class WindowStateUnknown implements Exception {
  const WindowStateUnknown();

  @override
  String toString() =>
      'WindowStateUnknown: the runner sent no full screen state';
}

/// The Windows runner's window (channel `sat/window`). Full screen is a
/// borderless window over the monitor the window is on; the previous placement,
/// maximised or not, is restored on exit.
///
/// Capture protection (`sat/secure_screen`) is a separate channel and is not
/// touched by anything here.
final class WindowsWindow {
  WindowsWindow({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('sat/window');

  final MethodChannel _channel;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  /// Uses the Windows theme when [dark] is null.
  Future<void> setTitleBarDark({required bool? dark}) async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('setTitleBarDark', dark);
  }

  /// Un-minimises the window and brings it to the front.
  Future<void> restore() async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('restore');
  }

  /// Keeps the display and system awake on Windows while [enabled] is true.
  Future<void> setKeepAwake({required bool enabled}) async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('setKeepAwake', enabled);
  }

  /// Asks the runner for full screen on or off and returns the state the
  /// window is really in afterwards. It can differ from [enabled] when the
  /// runner could not reach it, so callers must use the answer.
  Future<bool> setFullScreen({required bool enabled}) async {
    final state = await _channel.invokeMethod<bool>('setFullScreen', enabled);
    if (state == null) throw const WindowStateUnknown();
    return state;
  }
}
