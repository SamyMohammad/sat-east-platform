import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';

/// Desktop and test builds, where no capture protection exists.
final class NoopSecureScreen implements SecureScreen {
  const NoopSecureScreen();

  @override
  CapturePlatform get platform => CapturePlatform.web;

  @override
  bool get requiresConfirmation => false;

  @override
  Future<void> enable() async {}

  @override
  Future<void> disable() async {}

  @override
  Stream<CaptureEvent> get captureEvents => const Stream.empty();

  @override
  Stream<bool> get obscured => const Stream.empty();
}
