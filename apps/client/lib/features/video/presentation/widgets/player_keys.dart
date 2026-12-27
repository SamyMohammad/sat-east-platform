import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The player's keyboard: Space plays or pauses, the arrows move 10 seconds,
/// F is full screen and M is mute. Wraps the picture and the controls, so the
/// keys work wherever focus is inside the player.
class PlayerKeys extends StatelessWidget {
  const PlayerKeys({
    required this.focusNode,
    required this.onTogglePlay,
    required this.onSeekBy,
    required this.onToggleFullscreen,
    required this.onToggleMute,
    required this.child,
    super.key,
  });

  static const double step = 10;

  /// Holds focus while no single control does.
  final FocusNode focusNode;
  final VoidCallback onTogglePlay;
  final ValueChanged<double> onSeekBy;
  final VoidCallback onToggleFullscreen;
  final VoidCallback onToggleMute;
  final Widget child;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      onSeekBy(key == LogicalKeyboardKey.arrowLeft ? -step : step);
      return KeyEventResult.handled;
    }
    final action = switch (key) {
      LogicalKeyboardKey.space => onTogglePlay,
      LogicalKeyboardKey.keyF => onToggleFullscreen,
      LogicalKeyboardKey.keyM => onToggleMute,
      _ => null,
    };
    if (action == null) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.space && !node.hasPrimaryFocus) {
      // A focused button keeps Space for itself.
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused != null &&
          Actions.maybeFind<ActivateIntent>(focused) != null) {
        return KeyEventResult.ignored;
      }
    }
    // A held key toggles once.
    if (event is KeyDownEvent) action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode,
    autofocus: true,
    onKeyEvent: _onKey,
    child: child,
  );
}
