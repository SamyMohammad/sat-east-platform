import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_state.dart';
import 'package:sat_east_client/core/window/windows_window.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_state.dart';

/// Keeps the screen awake while the video plays, since watching means no
/// input. Released on pause, end, error, the protection cover, a minimised or
/// hidden window (the video plays on) and leaving the page. Windows only: a
/// browser does this itself.
class KeepAwakeWhilePlaying extends StatefulWidget {
  const KeepAwakeWhilePlaying({required this.child, super.key});

  final Widget child;

  @override
  State<KeepAwakeWhilePlaying> createState() => _KeepAwakeWhilePlayingState();
}

class _KeepAwakeWhilePlayingState extends State<KeepAwakeWhilePlaying> {
  WindowsWindow? _window;
  ErrorReporter? _reporter;
  StreamSubscription<VideoPlayerState>? _player;
  StreamSubscription<SecureScreenState>? _protection;
  AppLifecycleListener? _lifecycle;
  bool _hidden = false;
  bool _awake = false;

  @override
  void initState() {
    super.initState();
    if (!WindowsWindow.isSupported || !getIt.isRegistered<WindowsWindow>()) {
      return;
    }
    _window = getIt<WindowsWindow>();
    if (getIt.isRegistered<ErrorReporter>()) {
      _reporter = getIt<ErrorReporter>();
    }
    final player = context.read<VideoPlayerCubit>();
    final secure = SecureScreenScope.maybeOf(context);
    void update() {
      final state = player.state;
      // Buffering is part of playing: letting go there could blank the screen.
      _set(
        awake:
            !_hidden &&
            state is VideoPlayerReady &&
            (state.status == EngineStatus.playing ||
                state.status == EngineStatus.buffering) &&
            !(secure?.state.contentBlocked ?? false),
      );
    }

    _player = player.stream.listen((_) => update());
    _protection = secure?.stream.listen((_) => update());
    _hidden = switch (WidgetsBinding.instance.lifecycleState) {
      AppLifecycleState.hidden ||
      AppLifecycleState.paused ||
      AppLifecycleState.detached => true,
      AppLifecycleState.resumed || AppLifecycleState.inactive || null => false,
    };
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _hidden = true;
        update();
      },
      onShow: () {
        _hidden = false;
        update();
      },
    );
    update();
  }

  @override
  void dispose() {
    unawaited(_player?.cancel());
    unawaited(_protection?.cancel());
    _lifecycle?.dispose();
    _set(awake: false);
    super.dispose();
  }

  void _set({required bool awake}) {
    final window = _window;
    if (window == null || awake == _awake) return;
    _awake = awake;
    unawaited(_send(window, awake: awake));
  }

  Future<void> _send(WindowsWindow window, {required bool awake}) async {
    try {
      await window.setKeepAwake(enabled: awake);
    } on Object catch (error, stack) {
      await _reporter?.captureError(error, stack, hint: 'Keep awake');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
