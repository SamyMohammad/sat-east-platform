import 'dart:io';

import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/core/window/windows_window.dart';
import 'package:sat_east_client/features/video/data/services/native_video_engine.dart';
import 'package:sat_east_client/features/video/data/services/video_engine_stub.dart';
import 'package:sat_east_client/features/video/data/services/windows_player_logs.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';

VideoEngine createVideoEngine(VideoProvider provider) => videoEngineForPlatform(
  provider,
  Platform.operatingSystem,
  silenceNativeLogs: silenceWindowsPlayerLogs,
);

/// Android and iOS use their own `video_player` backends. Windows has none, so
/// the `fvp` plugin supplies one (vendored under `third_party/fvp`, Windows
/// only, registered by Flutter itself) and the engine drives the runner's
/// window for full screen. Other desktops have no player yet.
///
/// [os] is a `Platform.operatingSystem` value and [silenceNativeLogs] the
/// call that mutes the native player's logs; both are parameters so tests can
/// cover every platform from one host without loading a native library.
VideoEngine videoEngineForPlatform(
  VideoProvider provider,
  String os, {
  required void Function() silenceNativeLogs,
}) => switch (os) {
  'android' || 'ios' => switch (provider) {
    VideoProvider.r2Hls => NativeVideoEngine(),
  },
  'windows' => switch (provider) {
    VideoProvider.r2Hls => () {
      silenceNativeLogs();
      return NativeVideoEngine(
        setWindowFullScreen: WindowsWindow().setFullScreen,
      );
    }(),
  },
  _ => const VideoEngineStub(),
};
