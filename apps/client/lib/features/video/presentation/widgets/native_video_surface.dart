import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Draws a native engine's video, letterboxed to its aspect ratio.
class NativeVideoSurface extends StatelessWidget {
  const NativeVideoSurface({required this.source, super.key});

  final ValueListenable<VideoPlayerController?> source;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<VideoPlayerController?>(
        valueListenable: source,
        builder: (context, controller, _) => controller == null
            ? const SizedBox.expand()
            : Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
              ),
      );
}
