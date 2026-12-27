import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/features/video/domain/repositories/player_preferences.dart';

abstract final class VideoCopy {
  static const title = 'Video';
  static const retry = 'Retry';
  static const playHere = 'Play here';
  static const play = 'Play';
  static const pause = 'Pause';
  static const speed = 'Playback speed';
  static const seek = 'Playback position';
  static const mute = 'Mute';
  static const unmute = 'Unmute';
  static const volume = 'Volume';
  static const watched = 'Watched';
  static const watchAgain = 'Watch again';
  static const nextVideo = 'Next video';
  static const readNotes = 'Read the notes';
  static const startPractice = 'Start practice';
  static const saveFailed = 'Progress not saved. Retrying\u2026';
  static const fullscreen = 'Full screen';
  static const exitFullscreen = 'Exit full screen';
  static const back = 'Back to topic';
  static const loading = 'Loading video';
  static final List<(double, String)> speeds = [
    for (final rate in playbackRates) (rate, speedLabel(rate)),
  ];

  /// 1x, 1.25x: no trailing zeros.
  static String speedLabel(double rate) =>
      '${rate == rate.roundToDouble() ? rate.round() : rate}\u00d7';

  static String time(double seconds) {
    final s = seconds.isFinite && seconds > 0 ? seconds.floor() : 0;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// The action on the error screen: taking the stream back is not a retry.
  static String retryLabel(String code) =>
      code == ErrorCodes.playbackSuperseded ? playHere : retry;

  static String error(String code) => switch (code) {
    ErrorCodes.videoNeeded ||
    ErrorCodes.topicLocked => "This video isn't open yet.",
    ErrorCodes.notEnrolled => 'Your access to this course has ended.',
    ErrorCodes.accessExpired => LearningCopy.expiredBody,
    ErrorCodes.deviceRevoked => 'This device was signed out. Sign in again.',
    ErrorCodes.rateLimited => 'Too many tries. Wait a minute and retry.',
    ErrorCodes.unsupported => 'Video plays in the web app for now.',
    ErrorCodes.playbackSuperseded =>
      'This video is playing somewhere else. '
          'Only one video can play at a time.',
    ErrorCodes.network =>
      "Couldn't load the video. Check your connection and try again.",
    _ => "Couldn't load the video. Try again.",
  };
}
