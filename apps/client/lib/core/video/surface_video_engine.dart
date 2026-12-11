import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

/// An engine that plays into a native `video_player` surface (Android/iOS)
/// instead of a registered web platform view. Presentation draws it.
// ignore: one_member_abstracts, a seam the cubit and screen depend on.
abstract interface class SurfaceVideoEngine {
  /// The attached controller, or null while nothing is attached.
  ValueListenable<VideoPlayerController?> get surface;
}
