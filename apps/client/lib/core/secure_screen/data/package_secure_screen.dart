import 'dart:async';

import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';
import 'package:screen_protector/screen_protector.dart';

/// Android and iOS via `screen_protector`.
///
/// Android: `FLAG_SECURE` blanks screenshots, recordings and the recents
/// thumbnail. iOS: the secure text-field layer renders screenshots black,
/// the blur covers the app switcher, and the plugin reports screenshots and
/// `UIScreen.isCaptured` changes (recordings, mirroring).
final class PackageSecureScreen implements SecureScreen {
  PackageSecureScreen({required this.platform})
    : assert(
        platform == CapturePlatform.android || platform == CapturePlatform.ios,
        'PackageSecureScreen is for mobile only',
      );

  @override
  final CapturePlatform platform;

  final _events = StreamController<CaptureEvent>.broadcast(sync: true);
  final _obscured = StreamController<bool>.broadcast(sync: true);
  bool _enabled = false;
  bool _recording = false;

  bool get _isIos => platform == CapturePlatform.ios;

  @override
  bool get requiresConfirmation => false;

  @override
  Stream<CaptureEvent> get captureEvents => _events.stream;

  @override
  Stream<bool> get obscured => _obscured.stream;

  @override
  Future<void> enable() async {
    if (_enabled) return;
    _enabled = true;
    await ScreenProtector.preventScreenshotOn();
    if (!_isIos) return;
    await ScreenProtector.protectDataLeakageWithBlur();
    // The listener methods exist on iOS only.
    ScreenProtector.addListener(_onScreenshot, _onScreenRecord);
    if (await ScreenProtector.isRecording()) _onScreenRecord(true);
  }

  @override
  Future<void> disable() async {
    if (!_enabled) return;
    _enabled = false;
    if (_isIos) {
      ScreenProtector.removeListener();
      await ScreenProtector.protectDataLeakageWithBlurOff();
      _setRecording(recording: false);
    }
    await ScreenProtector.preventScreenshotOff();
  }

  void _onScreenshot() {
    if (!_enabled) return;
    _events.add(const CaptureEvent(CaptureKind.screenshot));
  }

  void _onScreenRecord(bool captured) {
    if (!_enabled) return;
    _setRecording(recording: captured);
  }

  void _setRecording({required bool recording}) {
    if (recording == _recording) return;
    _recording = recording;
    if (recording) _events.add(const CaptureEvent(CaptureKind.recording));
    _obscured.add(recording);
  }
}
