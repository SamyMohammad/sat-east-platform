import 'dart:io';

import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/video/data/services/native_video_engine.dart';
import 'package:sat_east_client/features/video/data/services/video_engine_stub.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';

VideoEngine createVideoEngine(VideoProvider provider) =>
    Platform.isAndroid || Platform.isIOS
    ? switch (provider) {
        VideoProvider.r2Hls => NativeVideoEngine(),
      }
    : const VideoEngineStub();
