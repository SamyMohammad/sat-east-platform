sealed class VideoPlayback {
  const VideoPlayback({required this.resumeS, required this.sessionId});

  final int resumeS;

  /// The stream session this grant belongs to (SEC-11). Null only for staff,
  /// who are exempt from the one-video rule.
  final String? sessionId;
}

final class HlsPlayback extends VideoPlayback {
  const HlsPlayback({
    required this.hlsUrl,
    required this.expiresAt,
    required this.watermarkName,
    required this.watermarkShortId,
    required super.resumeS,
    required super.sessionId,
  });

  final String hlsUrl;
  final DateTime expiresAt;
  final String watermarkName;
  final String watermarkShortId;

  String get watermarkText => '$watermarkName \u00b7 $watermarkShortId';
}
