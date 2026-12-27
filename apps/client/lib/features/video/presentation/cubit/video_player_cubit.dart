import 'dart:async';
import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/entities/video_settings.dart';
import 'package:sat_east_client/features/video/domain/entities/watched_span.dart';
import 'package:sat_east_client/features/video/domain/repositories/player_preferences.dart';
import 'package:sat_east_client/features/video/domain/repositories/video_repository.dart';
import 'package:sat_east_client/features/video/domain/services/progress_tracker.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';

/// A save that failed this way may work later: playback goes on meanwhile.
/// Every other code stops it at once.
const Set<String> _retryableSaveErrors = {
  ErrorCodes.network,
  ErrorCodes.internal,
};

/// How many heartbeats the server may stay unreachable before playback stops.
const _saveGraceHeartbeats = 3;

/// A span the server has not accepted yet.
class _Unsaved {
  _Unsaved(this.assetId, this.span, this.positionS, this.sessionId);

  final String assetId;
  final WatchedSpan span;
  final int positionS;

  /// Replaced when the same video gets a new grant, so the span still counts.
  String? sessionId;
}

class VideoPlayerCubit extends Cubit<VideoPlayerState> {
  VideoPlayerCubit(
    this._repo,
    this._engineFor, {
    required this.periodic,
    required this.now,
    PlayerPreferences? preferences,
  }) : _preferences = preferences ?? MemoryPlayerPreferences(),
       super(const VideoPlayerLoading());

  final VideoRepository _repo;
  final VideoEngine Function(VideoProvider) _engineFor;
  final Timer Function(Duration, void Function(Timer)) periodic;
  final DateTime Function() now;
  final PlayerPreferences _preferences;
  bool _muted = false;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  final List<DateTime> _recoveries = [];
  VideoEngine? _engine;
  ProgressTracker? _tracker;
  Timer? _heartbeat;
  Timer? _watchdog;
  DateTime? _lastMovement;
  String? _assetId;
  VideoProvider? _provider;

  /// The stream session of the current grant (SEC-11); null for staff.
  String? _sessionId;

  /// A session the server refused: its remaining spans are never sent.
  String? _supersededSession;
  int _intervalS = 0;
  double _positionS = 0;
  int _generation = 0;
  bool _closing = false;
  bool _recovering = false;

  /// Paid content is hidden by capture protection (SEC-13): nothing plays.
  bool _contentHidden = false;
  Future<void> _saveQueue = Future.value();

  /// Oldest first; an entry leaves only once the server accepted it.
  final List<_Unsaved> _unsaved = [];
  Timer? _retry;
  Timer? _grace;
  int _saveFailures = 0;

  /// Where the viewer was when playback stopped with an error.
  ({String assetId, double positionS, bool playing})? _interrupted;
  Future<void>? _closingFuture;

  bool get _active => !isClosed && !_closing;
  String? get viewType => _engine?.viewType;

  /// The attached engine. Presentation checks whether it draws its own
  /// surface (native builds), so plugin types stay out of this eager file.
  VideoEngine? get engine => _engine;

  /// Provider may be omitted on a deep link; the grant identifies the engine.
  Future<void> load(String assetId, [VideoProvider? provider]) async {
    if (!_active) return;
    final generation = ++_generation;
    _stopTimers();
    await _cancelSubscriptions();
    if (!_active || generation != _generation) return;
    // The old session's pending spans go first, under the previous generation
    // so a refusal can never surface as an error of this new load.
    await _flush(generation: generation - 1, immediately: true);
    if (!_active || generation != _generation) return;
    // What another video still owes cannot be sent under the new session.
    _unsaved.removeWhere((entry) => entry.assetId != assetId);
    _resetSaveRetry();
    if (_interrupted?.assetId != assetId) _interrupted = null;
    final oldEngine = _engine;
    _engine = null;
    await oldEngine?.dispose();
    if (!_active || generation != _generation) return;
    // The stream granted for this video is renewed, however the last load
    // ended; only a refusal ("Play here") takes it over.
    if (_assetId != assetId) _sessionId = null;
    _assetId = assetId;
    _provider = provider;
    _recoveries.clear();
    _recovering = false;
    _tracker = null;
    emit(const VideoPlayerLoading());
    final settings = await _repo.loadSettings();
    if (!_active || generation != _generation) return;
    if (settings case Failure(:final error)) {
      _fail(error.code);
      return;
    }
    final config = (settings as Success<VideoSettings>).value;
    // The repository validates both configured periods at the data boundary.
    _intervalS = config.progressIntervalS;
    final watermarkMoveS = config.watermarkMoveS;
    // Renewing keeps the spans still waiting valid.
    final interrupted = _interrupted;
    final result = await _repo.requestPlayback(assetId, sessionId: _sessionId);
    if (!_active || generation != _generation) return;
    if (result case Failure(:final error)) {
      _fail(error.code);
      return;
    }
    var playback = (result as Success<VideoPlayback>).value;
    if (interrupted != null) {
      // Ours is newer than the server's, which missed the unsaved part.
      playback = _withResume(playback, interrupted.positionS.floor());
    }
    _sessionId = playback.sessionId;
    for (final entry in _unsaved) {
      entry.sessionId = _sessionId;
    }
    final actualProvider = switch (playback) {
      HlsPlayback() => VideoProvider.r2Hls,
    };
    final engine = _engineFor(actualProvider);
    _engine = engine;
    _subscribe(engine);
    emit(VideoPlayerLoading(viewType: engine.viewType));
    final attached = await engine.attach(playback);
    if (!_active || generation != _generation) return;
    if (attached case Failure(:final error)) {
      _fail(error.code);
      return;
    }
    _tracker = ProgressTracker(intervalS: _intervalS)
      ..onPosition(playback.resumeS.toDouble());
    _lastMovement = now();
    _positionS = playback.resumeS.toDouble();
    emit(
      VideoPlayerReady(
        playback: playback,
        status: EngineStatus.paused,
        positionS: playback.resumeS.toDouble(),
        durationS: engine.durationS,
        rate: _preferences.rate,
        volume: _preferences.volume,
        muted: _muted,
        fullscreen: false,
        done: false,
        watermarkMoveS: watermarkMoveS,
      ),
    );
    _interrupted = null;
    _applyPreferences();
    if ((interrupted?.playing ?? false) && !_contentHidden) engine.play();
    unawaited(_flush());
    _heartbeat = periodic(Duration(seconds: _intervalS), (_) {
      if (_active) unawaited(_flush(keepAlive: true));
    });
    _watchdog = periodic(const Duration(seconds: 1), (_) {
      final current = state;
      if (_active &&
          !_recovering &&
          current is VideoPlayerReady &&
          (current.status == EngineStatus.playing ||
              current.status == EngineStatus.buffering) &&
          _lastMovement != null &&
          now().difference(_lastMovement!) >= const Duration(seconds: 10)) {
        unawaited(_recover());
      }
    });
  }

  void _subscribe(VideoEngine engine) {
    _subscriptions
      ..add(engine.position.listen(_onPosition))
      ..add(engine.status.listen(_onStatus))
      ..add(engine.fatalErrors.listen((_) => unawaited(_recover())));
    if (engine case final FullscreenVideoEngine fullscreenEngine) {
      _subscriptions.add(
        fullscreenEngine.fullscreenChanges.listen((full) {
          if (state case final VideoPlayerReady ready when _active) {
            emit(ready.copyWith(fullscreen: full));
          }
        }),
      );
    }
  }

  void _onPosition(double position) {
    if (!_active || !position.isFinite || position < 0) return;
    final current = state;
    if (current is! VideoPlayerReady || _recovering) return;
    if (position != current.positionS) _lastMovement = now();
    _positionS = position;
    _tracker?.onPosition(position);
    emit(current.copyWith(positionS: position, durationS: _engine?.durationS));
  }

  void _onStatus(EngineStatus status) {
    if (!_active || _recovering) return;
    final current = state;
    if (current is! VideoPlayerReady) return;
    if (status == EngineStatus.playing && _contentHidden) {
      // Started behind the cover (SEC-13): stop it again.
      _engine?.pause();
    }
    if (status == EngineStatus.playing && current.status != status) {
      _lastMovement = now();
    }
    emit(current.copyWith(status: status, durationS: _engine?.durationS));
    if (status == EngineStatus.paused || status == EngineStatus.ended) {
      unawaited(_flush());
    }
  }

  Future<void> togglePlay() async {
    final current = state;
    if (!_active || current is! VideoPlayerReady || _recovering) return;
    if (current.status == EngineStatus.playing ||
        current.status == EngineStatus.buffering) {
      _engine?.pause();
      await _flush();
      if (!_active) return;
    } else if (!_contentHidden) {
      _engine?.play();
    }
  }

  /// Capture protection is unconfirmed or failed (SEC-13): a playing video
  /// pauses, and nothing starts until the content is shown again.
  void setContentHidden({required bool hidden}) {
    if (!_active || hidden == _contentHidden) return;
    _contentHidden = hidden;
    final current = state;
    if (hidden && current is VideoPlayerReady) {
      // Also covers a play just requested whose status has not arrived yet.
      _engine?.pause();
      unawaited(_flush());
    }
  }

  void seek(double s) {
    final current = state;
    if (!_active ||
        current is! VideoPlayerReady ||
        !s.isFinite ||
        _recovering) {
      return;
    }
    final duration = current.durationS ?? double.infinity;
    final target = s.clamp(0.0, duration);
    unawaited(_flush());
    // Reset even for a small seek, which a position delta cannot identify.
    _tracker = ProgressTracker(intervalS: _intervalS)..onPosition(target);
    _lastMovement = now();
    _positionS = target;
    _engine?.seek(target);
    // Moving back from the end: there is something left to play again.
    final leftTheEnd =
        current.status == EngineStatus.ended && target < duration;
    emit(
      current.copyWith(
        positionS: target,
        status: leftTheEnd ? EngineStatus.paused : null,
      ),
    );
  }

  void setRate(double rate) {
    final current = state;
    if (!_active ||
        current is! VideoPlayerReady ||
        !playbackRates.contains(rate)) {
      return;
    }
    _engine?.setRate(rate);
    unawaited(_preferences.saveRate(rate));
    emit(current.copyWith(rate: rate));
  }

  void setVolume(double volume) {
    final current = state;
    if (!_active || current is! VideoPlayerReady || !volume.isFinite) return;
    final value = volume.clamp(0.0, 1.0);
    _muted = false;
    _engine?.setVolume(value);
    unawaited(_preferences.saveVolume(value));
    emit(current.copyWith(volume: value, muted: false));
  }

  void toggleMute() {
    final current = state;
    if (!_active || current is! VideoPlayerReady) return;
    // Unmuting a slider left at zero must still bring the sound back.
    if (current.volume == 0) return setVolume(1);
    _muted = !_muted;
    _engine?.setVolume(_muted ? 0 : current.volume);
    emit(current.copyWith(muted: _muted));
  }

  /// A new or re-attached player starts at full volume and normal speed.
  void _applyPreferences() {
    final current = state;
    if (current is! VideoPlayerReady) return;
    if (current.rate != 1) _engine?.setRate(current.rate);
    final volume = current.muted ? 0.0 : current.volume;
    if (volume != 1) _engine?.setVolume(volume);
  }

  /// Plays a finished video again from the start.
  void replay() {
    seek(0);
    if (_active && !_contentHidden && state is VideoPlayerReady) {
      _engine?.play();
    }
  }

  Future<void> toggleFullscreen() async {
    final current = state;
    if (!_active || current is! VideoPlayerReady) return;
    try {
      // The engine says what state it reached; a refusal must not look like
      // success.
      final full = current.fullscreen
          ? await _engine?.exitFullscreen()
          : await _engine?.requestFullscreen();
      if (!_active) return;
      if (state case final VideoPlayerReady ready) {
        emit(ready.copyWith(fullscreen: full ?? !current.fullscreen));
      }
    } on Object {
      if (_active) _fail(ErrorCodes.internal);
    }
  }

  /// Also what "Play here" does: loading takes the stream over.
  Future<void> retry() async {
    final id = _assetId;
    if (id != null && _active) await load(id, _provider);
  }

  /// Queues the pending spans and sends everything unsaved, one at a time.
  /// [generation] is the load the caller belongs to.
  /// [keepAlive] is the heartbeat: a playing player with nothing pending still
  /// sends an empty span, so the server notices when this stream was replaced
  /// (the tracker counts nothing when position events arrive further than one
  /// second apart, as in a throttled background tab).
  /// While a failed save backs off, only its retry sends, unless [immediately]
  /// (leaving the video) asks for one more try.
  Future<void> _flush({
    int? generation,
    bool keepAlive = false,
    bool immediately = false,
  }) {
    final tracker = _tracker;
    final id = _assetId;
    if (isClosed || id == null) return _saveQueue;
    var spans = tracker != null && tracker.hasPending
        ? tracker.takeSpans()
        : const <WatchedSpan>[];
    final position = _positionS.floor();
    if (spans.isEmpty && _unsaved.isEmpty && keepAlive && _isPlaying) {
      spans = [WatchedSpan(fromS: position, toS: position)];
    }
    // Taken now: a later load must not retarget these spans to a new session.
    _unsaved.addAll([
      for (final span in spans) _Unsaved(id, span, position, _sessionId),
    ]);
    if (_unsaved.isEmpty || (_retry != null && !immediately)) {
      return _saveQueue;
    }
    final forGeneration = generation ?? _generation;
    return _saveQueue = _saveQueue.then(
      (_) => _send(forGeneration, immediately: immediately),
    );
  }

  Future<void> _send(int generation, {required bool immediately}) async {
    while (_unsaved.isNotEmpty) {
      // An attempt queued before the last failure waits for the retry too.
      if (isClosed || (_retry != null && !immediately)) return;
      final entry = _unsaved.first;
      if (entry.sessionId != null && entry.sessionId == _supersededSession) {
        _unsaved.remove(entry);
        continue;
      }
      final result = await _repo.saveProgress(
        entry.assetId,
        entry.span,
        entry.positionS,
        sessionId: entry.sessionId,
      );
      final stale = !_active || generation != _generation;
      switch (result) {
        case Success(:final value):
          _unsaved.remove(entry);
          if (!stale) _onSaved(done: value.done);
        case Failure(:final error):
          if (error.code == ErrorCodes.playbackSuperseded) {
            _supersededSession = entry.sessionId;
            _unsaved.removeWhere((e) => e.sessionId == entry.sessionId);
            // Expected when leaving: nothing to show and nothing to report.
            if (stale) continue;
            _fail(error.code);
            return;
          }
          final retryable = _retryableSaveErrors.contains(error.code);
          // The server will never take it: sending it again cannot help.
          if (!retryable) _unsaved.remove(entry);
          if (stale) {
            addError(AppError(error.code), StackTrace.current);
          } else if (retryable) {
            _retryLater(error.code);
          } else {
            _unsaved.clear();
            _fail(error.code);
          }
          return;
      }
    }
  }

  void _onSaved({required bool done}) {
    _resetSaveRetry();
    if (state case final VideoPlayerReady ready) {
      emit(ready.copyWith(done: done, saveFailed: false));
    }
  }

  /// Keeps playing and tries again: 2, 4, 8 seconds, never slower than the
  /// heartbeat, until the grace period runs out.
  void _retryLater(String code) {
    final current = state;
    // Already on an error page: the spans simply wait.
    if (current is! VideoPlayerReady) return;
    _grace ??= periodic(
      Duration(seconds: _intervalS * _saveGraceHeartbeats),
      (timer) {
        timer.cancel();
        if (_active) _fail(code);
      },
    );
    _retry?.cancel();
    _retry = periodic(
      Duration(seconds: min(2 << min(_saveFailures++, 10), _intervalS)),
      (timer) {
        timer.cancel();
        _retry = null;
        if (_active) unawaited(_flush());
      },
    );
    emit(current.copyWith(saveFailed: true));
  }

  void _resetSaveRetry() {
    _retry?.cancel();
    _retry = null;
    _grace?.cancel();
    _grace = null;
    _saveFailures = 0;
  }

  Future<void> _recover() async {
    final current = state;
    final id = _assetId;
    if (!_active || _recovering || current is! VideoPlayerReady || id == null) {
      return;
    }
    final recoveryTime = now();
    _recoveries.removeWhere(
      (t) => recoveryTime.difference(t) >= const Duration(minutes: 1),
    );
    if (_recoveries.length >= 3) {
      _fail(ErrorCodes.internal);
      return;
    }
    _recoveries.add(recoveryTime);
    _recovering = true;
    final generation = _generation;
    await _flush();
    if (!_active || generation != _generation) return;
    if (state is! VideoPlayerReady) {
      _recovering = false;
      return;
    }
    // Renew the session we hold: recovery must never take the stream over.
    final result = await _repo.requestPlayback(id, sessionId: _sessionId);
    if (!_active || generation != _generation) return;
    // A heartbeat may have stopped the player while the renewal was in flight:
    // its error stays.
    if (state is! VideoPlayerReady) {
      _recovering = false;
      return;
    }
    if (result case Failure(:final error)) {
      _fail(error.code);
      return;
    }
    final playback = _withResume(
      (result as Success<VideoPlayback>).value,
      current.positionS.floor(),
    );
    final attached = await _engine!.attach(playback);
    if (!_active || generation != _generation) return;
    final latest = state;
    if (latest is! VideoPlayerReady) {
      _recovering = false;
      return;
    }
    if (attached case Failure(:final error)) {
      _fail(error.code);
      return;
    }
    _tracker = ProgressTracker(intervalS: _intervalS)
      ..onPosition(current.positionS);
    _lastMovement = now();
    _recovering = false;
    emit(
      latest.copyWith(
        playback: playback,
        status: EngineStatus.paused,
        durationS: _engine!.durationS,
      ),
    );
    _applyPreferences();
    if (!_contentHidden &&
        (current.status == EngineStatus.playing ||
            current.status == EngineStatus.buffering)) {
      _engine!.play();
    }
  }

  bool get _isPlaying {
    final current = state;
    return current is VideoPlayerReady &&
        current.status == EngineStatus.playing;
  }

  void _fail(String code) {
    if (!_active) return;
    _stopTimers();
    _recovering = false;
    if (code == ErrorCodes.playbackSuperseded) {
      _interrupted = null;
    } else if (state case final VideoPlayerReady ready) {
      _interrupted = (
        assetId: _assetId!,
        positionS: ready.positionS,
        playing:
            ready.status == EngineStatus.playing ||
            ready.status == EngineStatus.buffering,
      );
    }
    if (code == ErrorCodes.playbackSuperseded) {
      // Stop at once and send nothing more for this session.
      _supersededSession = _sessionId;
      _tracker = null;
      _unsaved.removeWhere((entry) => entry.sessionId == _sessionId);
      _sessionId = null;
    }
    final wasFullscreen =
        state is VideoPlayerReady && (state as VideoPlayerReady).fullscreen;
    emit(VideoPlayerError(code));
    _engine?.pause();
    // A desktop window stays borderless otherwise, behind an error page.
    if (wasFullscreen) {
      if (_engine case final WindowFullscreenVideoEngine window) {
        unawaited(window.restoreWindow());
      }
    }
  }

  void _stopTimers() {
    _heartbeat?.cancel();
    _watchdog?.cancel();
    _resetSaveRetry();
  }

  Future<void> _cancelSubscriptions() async {
    final subscriptions = _subscriptions.toList();
    _subscriptions.clear();
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
  }

  @override
  Future<void> close() async {
    if (_closing) {
      await _closingFuture;
      return;
    }
    _closing = true;
    _closingFuture = _closeResources();
    await _closingFuture;
    await super.close();
  }

  Future<void> _closeResources() async {
    _stopTimers();
    _engine?.pause();
    await _cancelSubscriptions();
    if (isClosed) return;
    await _flush(immediately: true);
    if (isClosed) return;
    final engine = _engine;
    if (engine != null) {
      try {
        await engine.exitFullscreen();
      } on Object {
        addError(const AppError(ErrorCodes.internal), StackTrace.current);
      }
      if (isClosed) return;
      if (state case final VideoPlayerReady ready when ready.fullscreen) {
        emit(ready.copyWith(fullscreen: false));
      }
      await engine.dispose();
      if (isClosed) return;
    }
  }
}

VideoPlayback _withResume(VideoPlayback playback, int resumeS) =>
    switch (playback) {
      HlsPlayback() => HlsPlayback(
        hlsUrl: playback.hlsUrl,
        expiresAt: playback.expiresAt,
        watermarkName: playback.watermarkName,
        watermarkShortId: playback.watermarkShortId,
        resumeS: resumeS,
        sessionId: playback.sessionId,
      ),
    };
