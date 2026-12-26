import 'package:flutter/services.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';

/// The runner could not put the window out of reach of screen capture.
final class SecureScreenUnavailable implements Exception {
  const SecureScreenUnavailable(this.affinity);

  /// What `GetWindowDisplayAffinity` reported after the attempt.
  final int affinity;

  @override
  String toString() => 'SecureScreenUnavailable: display affinity is $affinity';
}

/// Windows via `SetWindowDisplayAffinity` in the runner (channel
/// `sat/secure_screen`). The runner tries `WDA_EXCLUDEFROMCAPTURE`, then
/// `WDA_MONITOR`, and returns the affinity actually in force: 0 means the
/// window can still be captured, so that is an error, never a quiet success.
///
/// Windows reports no capture attempts, so both streams stay silent.
final class WindowsSecureScreen implements SecureScreen {
  WindowsSecureScreen({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('sat/secure_screen');

  final MethodChannel _channel;

  /// The affinity read back by the runner on the last call, if any.
  int? affinity;

  /// True only when the last read-back shows a capture flag in force.
  bool get isProtected => (affinity ?? 0) != 0;

  // No events are emitted, so this is never sent to the server, which
  // accepts web / android / ios only. `web` matches `NoopSecureScreen`.
  @override
  CapturePlatform get platform => CapturePlatform.web;

  @override
  bool get requiresConfirmation => true;

  @override
  Stream<CaptureEvent> get captureEvents => const Stream.empty();

  @override
  Stream<bool> get obscured => const Stream.empty();

  @override
  Future<void> enable() async {
    affinity = null;
    final value = await _channel.invokeMethod<int>('enable');
    affinity = value ?? 0;
    if (affinity == 0) throw const SecureScreenUnavailable(0);
  }

  @override
  Future<void> disable() async {
    affinity = null;
    final value = await _channel.invokeMethod<int>('disable');
    affinity = value ?? 0;
    if (affinity != 0) throw SecureScreenUnavailable(affinity!);
  }
}
