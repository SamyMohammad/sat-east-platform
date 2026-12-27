import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/video/surface_video_engine.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:video_player/video_player.dart';

/// ExoPlayer / AVPlayer / `fvp` engine behind `video_player` for non-web builds.
///
/// Full screen is the phone's immersive landscape mode, unless a window
/// callback is given: on Windows it asks the runner to make the window full
/// screen instead and reports the state the runner reached.
class NativeVideoEngine
    implements VideoEngine, SurfaceVideoEngine, WindowFullscreenVideoEngine {
  NativeVideoEngine({
    VideoPlayerController Function(Uri)? controllerFactory,
    this._setWindowFullScreen,
  }) : _controllerFactory =
           controllerFactory ??
           ((uri) => VideoPlayerController.networkUrl(
             uri,
             formatHint: VideoFormat.hls,
           )),
       viewType = 'native-video-${_nextId++}';

  static int _nextId = 0;
  static const _initTimeout = Duration(seconds: 20);

  final VideoPlayerController Function(Uri) _controllerFactory;
  final Future<bool> Function({required bool enabled})? _setWindowFullScreen;
  final _positions = StreamController<double>.broadcast();
  final _statuses = StreamController<EngineStatus>.broadcast();
  final _errors = StreamController<AppError>.broadcast();
  final _surface = ValueNotifier<VideoPlayerController?>(null);
  VideoPlayerController? _controller;
  Completer<void>? _cancel;
  int _generation = 0;
  bool _disposed = false;
  bool _errored = false;
  bool _fullscreen = false;
  EngineStatus? _lastStatus;
  double? _lastPosition;

  @override
  final String viewType;
  @override
  Stream<double> get position => _positions.stream;
  @override
  Stream<EngineStatus> get status => _statuses.stream;
  @override
  Stream<AppError> get fatalErrors => _errors.stream;

  @override
  double? get durationS {
    final value = _controller?.value;
    if (value == null || !value.isInitialized) return null;
    final seconds = value.duration.inMilliseconds / 1000;
    return seconds > 0 ? seconds : null;
  }

  @override
  Future<Result<void>> attach(VideoPlayback playback) async {
    if (_disposed || playback is! HlsPlayback) {
      return const Failure(AppError(ErrorCodes.internal));
    }
    final generation = ++_generation;
    _release();
    _emitStatus(EngineStatus.loading);
    try {
      final cancel = _cancel = Completer<void>();
      final controller = _controllerFactory(Uri.parse(playback.hlsUrl));
      _controller = controller;
      await Future.any<void>([
        controller.initialize().timeout(_initTimeout),
        cancel.future,
      ]);
      if (_disposed || generation != _generation) {
        if (_controller == controller) _release();
        return const Failure(AppError(ErrorCodes.internal));
      }
      if (playback.resumeS > 0) {
        await controller.seekTo(Duration(seconds: playback.resumeS));
      }
      if (_disposed || generation != _generation) {
        return const Failure(AppError(ErrorCodes.internal));
      }
      _errored = false;
      _lastPosition = null;
      controller.addListener(_onValue);
      _surface.value = controller;
      _emitStatus(EngineStatus.paused);
      return const Success(null);
    } on Object {
      if (generation == _generation) _release();
      return const Failure(AppError(ErrorCodes.internal));
    }
  }

  void _onValue() {
    final controller = _controller;
    if (_disposed || controller == null) return;
    final value = controller.value;
    if (value.hasError) {
      if (!_errored) {
        _errored = true;
        _errors.add(const AppError(ErrorCodes.internal));
      }
      return;
    }
    if (!value.isInitialized) return;
    _emitStatus(
      value.isCompleted
          ? EngineStatus.ended
          : value.isPlaying && value.isBuffering
          ? EngineStatus.buffering
          : value.isPlaying
          ? EngineStatus.playing
          : EngineStatus.paused,
    );
    if (value.isPlaying || value.isCompleted) _emitPosition(value.position);
  }

  void _emitStatus(EngineStatus status) {
    if (_disposed || status == _lastStatus) return;
    _lastStatus = status;
    _statuses.add(status);
  }

  void _emitPosition(Duration position) {
    final seconds = position.inMilliseconds / 1000;
    if (_disposed ||
        !seconds.isFinite ||
        seconds < 0 ||
        seconds == _lastPosition) {
      return;
    }
    _lastPosition = seconds;
    _positions.add(seconds);
  }

  @override
  void play() {
    final controller = _controller;
    if (controller != null) unawaited(_safely(controller.play()));
  }

  @override
  void pause() {
    final controller = _controller;
    if (controller == null) return;
    unawaited(_safely(controller.pause()));
    _emitPosition(controller.value.position);
  }

  @override
  void seek(double s) {
    final controller = _controller;
    if (controller == null || !s.isFinite) return;
    final max = controller.value.duration.inMilliseconds / 1000;
    final target = s.clamp(0.0, max);
    unawaited(
      _safely(
        controller.seekTo(Duration(milliseconds: (target * 1000).round())),
      ),
    );
  }

  @override
  void setRate(double r) {
    final controller = _controller;
    if (controller != null) unawaited(_safely(controller.setPlaybackSpeed(r)));
  }

  Future<void> _safely(Future<void> action) async {
    try {
      await action;
    } on Object {
      if (!_disposed && !_errored) {
        _errored = true;
        _errors.add(const AppError(ErrorCodes.internal));
      }
    }
  }

  @override
  void setVolume(double v) {
    final controller = _controller;
    if (controller != null) unawaited(_safely(controller.setVolume(v)));
  }

  @override
  Future<bool> requestFullscreen() async {
    final window = _setWindowFullScreen;
    if (window != null) return _askWindow(window, enabled: true);
    _fullscreen = true;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    return true;
  }

  @override
  Future<bool> exitFullscreen() async {
    final window = _setWindowFullScreen;
    if (window != null) return _askWindow(window, enabled: false);
    _fullscreen = false;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const []);
    return false;
  }

  /// The window's own answer is the truth. When the runner cannot be asked,
  /// the state stays what it was: playback must not fail over a window, and
  /// the caller must not be told something that did not happen.
  Future<bool> _askWindow(
    Future<bool> Function({required bool enabled}) window, {
    required bool enabled,
  }) async {
    try {
      _fullscreen = await window(enabled: enabled);
    } on Object {
      // Unchanged on purpose: see above. The next request asks again.
    }
    return _fullscreen;
  }

  @override
  Future<void> restoreWindow() async {
    if (_setWindowFullScreen != null && _fullscreen) await exitFullscreen();
  }

  void _release() {
    final controller = _controller;
    _controller = null;
    _surface.value = null;
    _lastStatus = null;
    final cancel = _cancel;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
    if (controller == null) return;
    controller.removeListener(_onValue);
    // Not awaited: dispose waits on a failed create that never completes.
    unawaited(
      controller.dispose().then<void>(
        (_) {},
        // The plugin may already have torn the player down.
        onError: (Object _) {},
      ),
    );
  }

  @override
  ValueListenable<VideoPlayerController?> get surface => _surface;

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    ++_generation;
    _release();
    _surface.dispose();
    try {
      if (_fullscreen) await exitFullscreen();
    } finally {
      await Future.wait([
        _positions.close(),
        _statuses.close(),
        _errors.close(),
      ]);
    }
  }
}
