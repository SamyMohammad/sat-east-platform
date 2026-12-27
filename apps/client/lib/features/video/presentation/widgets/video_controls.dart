import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/core/theme/app_type.dart';
import 'package:sat_east_client/features/video/domain/services/video_engine.dart';
import 'package:sat_east_client/features/video/presentation/video_copy.dart';
import 'package:sat_east_client/features/video/presentation/widgets/player_keys.dart';

class VideoControls extends StatefulWidget {
  const VideoControls({
    required this.status,
    required this.positionS,
    required this.durationS,
    required this.rate,
    required this.volume,
    required this.muted,
    required this.fullscreen,
    required this.onTogglePlay,
    required this.onSeek,
    required this.onSetRate,
    required this.onSetVolume,
    required this.onToggleMute,
    required this.onToggleFullscreen,
    this.onPointerDone,
    this.onMenuChanged,
    super.key,
  });

  final EngineStatus status;
  final double positionS;
  final double? durationS;
  final double rate;
  final double volume;
  final bool muted;
  final bool fullscreen;
  final VoidCallback onTogglePlay;
  final ValueChanged<double> onSeek;
  final ValueChanged<double> onSetRate;
  final ValueChanged<double> onSetVolume;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleFullscreen;

  /// A slider was let go with the pointer: the player can take focus back.
  final VoidCallback? onPointerDone;

  /// The speed menu opened or closed.
  final ValueChanged<bool>? onMenuChanged;

  @override
  State<VideoControls> createState() => _VideoControlsState();
}

class _VideoControlsState extends State<VideoControls> {
  late final FocusNode _seekFocus = FocusNode(onKeyEvent: _onSeekKey);

  /// The time under the thumb while it is dragged; the player seeks once, on
  /// release.
  double? _drag;

  /// A slider also reports the end of a keyboard or screen-reader step; only
  /// a pointer hands focus back to the player.
  bool _byPointer = false;

  void _markPointer(PointerDownEvent event) =>
      _byPointer = event.buttons == kPrimaryButton;

  /// After the slider had its turn to report the end of this pointer: one that
  /// changed nothing must not count for a later keyboard step.
  void _unmarkPointer(PointerEvent _) =>
      scheduleMicrotask(() => _byPointer = false);

  void _releaseFocus() {
    if (!_byPointer) return;
    _byPointer = false;
    widget.onPointerDone?.call();
  }

  @override
  void dispose() {
    _seekFocus.dispose();
    super.dispose();
  }

  /// The slider's own arrows move 5% of the video: ours move 10 seconds.
  KeyEventResult _onSeekKey(FocusNode node, KeyEvent event) {
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown => -1,
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => 1,
      _ => 0,
    };
    final keyboard = HardwareKeyboard.instance;
    // Alt+Left and the like belong to the app, not to the video.
    if (direction == 0 ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyUpEvent) {
      widget.onSeek(widget.positionS + direction * PlayerKeys.step);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final playing =
        widget.status == EngineStatus.playing ||
        widget.status == EngineStatus.buffering;
    final duration = widget.durationS;
    final seekable = duration != null && duration.isFinite && duration > 0;
    final max = seekable ? duration : 1.0;
    final position = (_drag ?? widget.positionS).clamp(0.0, max);
    final silent = widget.muted || widget.volume == 0;
    final timeStyle = AppType.count.copyWith(color: colors.onExamBar);
    const buttonSize = BoxConstraints(
      minWidth: AppSize.touchTarget,
      minHeight: AppSize.touchTarget,
    );
    return Material(
      color: colors.examBar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Listener(
                  onPointerDown: _markPointer,
                  onPointerUp: _unmarkPointer,
                  onPointerCancel: _unmarkPointer,
                  child: Semantics(
                    // Own node, or the value indicator is orphaned and
                    // Windows accessibility stops (SEC-13).
                    container: true,
                    label: VideoCopy.seek,
                    child: Slider(
                      focusNode: _seekFocus,
                      value: position,
                      max: max,
                      activeColor: colors.examBarPrimary,
                      inactiveColor: colors.examBarRule,
                      onChangeStart: seekable
                          ? (value) => setState(() => _drag = value)
                          : null,
                      onChanged: seekable
                          ? (value) {
                              setState(() => _drag = value);
                            }
                          : null,
                      onChangeEnd: seekable
                          ? (value) {
                              widget.onSeek(value);
                              setState(() => _drag = null);
                              _releaseFocus();
                            }
                          : null,
                    ),
                  ),
                ),
                if (_drag != null)
                  Positioned(
                    left: AppSpace.s4,
                    right: AppSpace.s4,
                    bottom: AppSize.touchTarget,
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment(position / max * 2 - 1, 0),
                        child: ColoredBox(
                          color: colors.examBar,
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpace.s1),
                            child: Text(
                              VideoCopy.time(position),
                              key: const ValueKey('seek-time'),
                              style: timeStyle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.s2,
              children: [
                IconButton(
                  color: colors.onExamBar,
                  constraints: buttonSize,
                  tooltip: playing ? VideoCopy.pause : VideoCopy.play,
                  onPressed: widget.onTogglePlay,
                  icon: Icon(playing ? AppIcons.pause : AppIcons.play),
                ),
                Text(
                  '${VideoCopy.time(position)} / '
                  '${VideoCopy.time(duration ?? 0)}',
                  style: timeStyle,
                ),
                IconButton(
                  color: colors.onExamBar,
                  constraints: buttonSize,
                  tooltip: silent ? VideoCopy.unmute : VideoCopy.mute,
                  onPressed: widget.onToggleMute,
                  icon: Icon(silent ? AppIcons.muted : AppIcons.volume),
                ),
                SizedBox(
                  width: AppSize.touchTarget * 2,
                  child: Listener(
                    onPointerDown: _markPointer,
                    onPointerUp: _unmarkPointer,
                    onPointerCancel: _unmarkPointer,
                    child: Semantics(
                      // Own node, or the value indicator is orphaned and
                      // Windows accessibility stops (SEC-13).
                      container: true,
                      label: VideoCopy.volume,
                      child: Slider(
                        value: silent ? 0 : widget.volume,
                        activeColor: colors.examBarPrimary,
                        inactiveColor: colors.examBarRule,
                        onChanged: widget.onSetVolume,
                        onChangeEnd: (_) => _releaseFocus(),
                      ),
                    ),
                  ),
                ),
                PopupMenuButton<double>(
                  tooltip: VideoCopy.speed,
                  initialValue: widget.rate,
                  // Full screen sits in the root overlay, above the tab
                  // navigator, so the menu must open there too.
                  useRootNavigator: true,
                  onOpened: () => widget.onMenuChanged?.call(true),
                  onCanceled: () => widget.onMenuChanged?.call(false),
                  onSelected: (rate) {
                    widget.onMenuChanged?.call(false);
                    widget.onSetRate(rate);
                  },
                  itemBuilder: (_) => [
                    for (final entry in VideoCopy.speeds)
                      PopupMenuItem(value: entry.$1, child: Text(entry.$2)),
                  ],
                  child: ConstrainedBox(
                    constraints: buttonSize,
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        VideoCopy.speedLabel(widget.rate),
                        style: timeStyle,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  color: colors.onExamBar,
                  constraints: buttonSize,
                  onPressed: widget.onToggleFullscreen,
                  tooltip: widget.fullscreen
                      ? VideoCopy.exitFullscreen
                      : VideoCopy.fullscreen,
                  icon: Icon(
                    widget.fullscreen
                        ? AppIcons.exitFullscreen
                        : AppIcons.fullscreen,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
