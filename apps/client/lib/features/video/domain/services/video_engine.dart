import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';

enum EngineStatus { idle, loading, playing, paused, buffering, ended }

abstract interface class VideoEngine {
  String get viewType;
  Stream<double> get position;
  Stream<EngineStatus> get status;
  Stream<AppError> get fatalErrors;
  double? get durationS;
  Future<Result<void>> attach(VideoPlayback playback);
  void play();
  void pause();
  void seek(double s);
  void setRate(double r);

  /// From 0 (silent) to 1.
  void setVolume(double v);

  /// Asks for full screen and returns whether it is on afterwards. An engine
  /// that cannot reach the state it was asked for answers with the state it is
  /// really in, never with the one that was requested.
  Future<bool> requestFullscreen();

  /// Leaves full screen and returns whether full screen is still on.
  Future<bool> exitFullscreen();
  Future<void> dispose();
}

/// Browser Escape can exit fullscreen without invoking our controls.
abstract interface class FullscreenVideoEngine {
  Stream<bool> get fullscreenChanges;
}

/// Full screen that takes over a desktop window: unlike a browser or a phone,
/// nothing else brings the window back, so playback that ends in an error
/// must hand it back explicitly.
// A capability marker the cubit asks for by type, like the one above.
// ignore: one_member_abstracts
abstract interface class WindowFullscreenVideoEngine {
  /// Leaves window full screen, if it is on. Never throws.
  Future<void> restoreWindow();
}
