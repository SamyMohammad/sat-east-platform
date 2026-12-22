import 'package:sat_east_client/core/errors/result.dart';

import 'package:sat_east_client/features/video/domain/entities/video_playback.dart';
import 'package:sat_east_client/features/video/domain/entities/video_settings.dart';
import 'package:sat_east_client/features/video/domain/entities/watched_span.dart';

abstract interface class VideoRepository {
  /// Without [sessionId] this takes the account's video stream over; with it,
  /// it renews that session or fails with `playback_superseded`.
  Future<Result<VideoPlayback>> requestPlayback(
    String assetId, {
    String? sessionId,
  });
  Future<Result<({int pct, bool done})>> saveProgress(
    String assetId,
    WatchedSpan span,
    int positionS, {
    String? sessionId,
  });
  Future<Result<VideoSettings>> loadSettings();
}
