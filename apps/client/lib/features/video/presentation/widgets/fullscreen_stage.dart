import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sat_east_client/core/theme/app_motion.dart';

/// A one-shot timer, injected so tests drive the clock.
typedef StartTimer = Timer Function(Duration duration, void Function() run);

/// The full screen layout: the controls lie over the picture and fade, with
/// the mouse pointer, after [idle] without movement while playing.
class FullscreenStage extends StatefulWidget {
  const FullscreenStage({
    required this.playing,
    required this.playerFocus,
    required this.picture,
    required this.onPictureTap,
    required this.onPictureDoubleTap,
    required this.controls,
    required this.notice,
    required this.watermark,
    this.overlay,
    this.startTimer = Timer.new,
    super.key,
  });

  static const idle = Duration(seconds: 3);

  final bool playing;

  /// The player's own focus node: focus below it means a control has focus.
  final FocusNode playerFocus;
  final Widget picture;
  final VoidCallback onPictureTap;
  final VoidCallback onPictureDoubleTap;

  /// Builds the controls; they report when a menu opens or closes.
  final Widget Function(ValueChanged<bool> onMenuChanged) controls;

  /// Stays visible while the controls are faded.
  final Widget notice;

  /// Painted last: nothing here may cover it.
  final Widget? watermark;

  /// Shown over the picture, under the controls.
  final Widget? overlay;
  final StartTimer startTimer;

  @override
  State<FullscreenStage> createState() => _FullscreenStageState();
}

class _FullscreenStageState extends State<FullscreenStage> {
  Timer? _timer;
  bool _visible = true;
  bool _menuOpen = false;

  /// A touch that found the controls hidden only brings them back.
  bool _revealingTouch = false;

  bool get _controlFocused =>
      widget.playerFocus.hasFocus && !widget.playerFocus.hasPrimaryFocus;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    widget.playerFocus.addListener(_wake);
    _restart();
  }

  @override
  void didUpdateWidget(FullscreenStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _wake();
  }

  @override
  void dispose() {
    _timer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    widget.playerFocus.removeListener(_wake);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    _wake();
    return false;
  }

  void _wake() {
    if (!mounted) return;
    if (!_visible) setState(() => _visible = true);
    _restart();
  }

  void _restart() {
    _timer?.cancel();
    if (!widget.playing) return;
    _timer = widget.startTimer(FullscreenStage.idle, () {
      // A menu or a focused control keeps them up.
      if (!mounted || _menuOpen || _controlFocused) return;
      setState(() => _visible = false);
    });
  }

  void _setMenuOpen(bool open) {
    _menuOpen = open;
    _wake();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: _visible ? MouseCursor.defer : SystemMouseCursors.none,
    onHover: (_) => _wake(),
    child: Listener(
      onPointerDown: (event) {
        _revealingTouch = !_visible && event.kind == PointerDeviceKind.touch;
        _wake();
      },
      onPointerMove: (_) => _wake(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.picture,
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!_revealingTouch) widget.onPictureTap();
            },
            onDoubleTap: widget.onPictureDoubleTap,
          ),
          ?widget.overlay,
          Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                widget.notice,
                IgnorePointer(
                  ignoring: !_visible,
                  child: AnimatedOpacity(
                    opacity: _visible ? 1 : 0,
                    duration: AppMotion.resolve(
                      context,
                      const Duration(milliseconds: 200),
                    ),
                    child: widget.controls(_setMenuOpen),
                  ),
                ),
              ],
            ),
          ),
          ?widget.watermark,
        ],
      ),
    ),
  );
}
