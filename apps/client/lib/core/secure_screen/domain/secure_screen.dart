import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';

/// Platform capture protection: blocks capture where the OS allows it and
/// reports capture attempts. Streams are silent while disabled.
abstract interface class SecureScreen {
  CapturePlatform get platform;

  /// True where paid content must stay hidden until [enable] has succeeded
  /// and been read back (Windows, SEC-13). False where protection is
  /// best-effort and a failure only gets reported (Android, iOS, web).
  bool get requiresConfirmation;

  /// Turns protection on; safe to call when already on.
  Future<void> enable();

  /// Turns protection off; safe to call when already off.
  Future<void> disable();

  /// Screenshot, recording and PrintScreen detections (broadcast).
  Stream<CaptureEvent> get captureEvents;

  /// True while the device says content must be hidden: window out of focus
  /// on web, screen being recorded on iOS (broadcast).
  Stream<bool> get obscured;
}
