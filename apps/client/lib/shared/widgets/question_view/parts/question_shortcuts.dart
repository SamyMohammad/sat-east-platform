import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/router/student_page.dart';
import 'package:sat_east_client/core/router/student_shortcuts.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/spr_input.dart';

final class _SelectChoiceIntent extends Intent {
  const _SelectChoiceIntent(this.index);
  final int index;
}

final class _EliminateChoiceIntent extends Intent {
  const _EliminateChoiceIntent(this.index);
  final int index;
}

final class _MarkIntent extends Intent {
  const _MarkIntent();
}

final class _PrevIntent extends Intent {
  const _PrevIntent();
}

final class _NextIntent extends Intent {
  const _NextIntent();
}

/// An [Action] that is enabled only when [enabled] says so, so a disabled
/// shortcut lets the key event keep bubbling.
final class _GatedAction<T extends Intent> extends Action<T> {
  _GatedAction({required this.enabled, required this.run});

  final bool Function(T intent) enabled;
  final void Function(T intent) run;

  @override
  bool isEnabled(T intent) => enabled(intent);

  @override
  Object? invoke(T intent) {
    run(intent);
    return null;
  }
}

/// Keyboard shortcuts for `QuestionView`: A-D select, Shift+A-D cross out,
/// M marks, left / right arrows go back / forward. Owns an autofocus node so
/// keys work without clicking into the view. Each callback arrives already
/// gated by the caller; a null callback disables its key.
class QuestionShortcuts extends StatefulWidget {
  const QuestionShortcuts({
    required this.child,
    required this.labels,
    required this.choicesInteractive,
    super.key,
    this.onSelect,
    this.onEliminate,
    this.onMark,
    this.onPrev,
    this.onNext,
    this.onPrimary,
  });

  final Widget child;
  final List<String> labels;
  final bool choicesInteractive;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onEliminate;
  final VoidCallback? onMark;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onPrimary;

  /// Whether this device has the keyboard UI: shortcuts help and autofocus.
  static bool supportsKeyboardUi(BuildContext context) =>
      Env.isNativeDesktop ||
      (kIsWeb &&
          defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS &&
          AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
              AppLayout.expanded);

  static bool acceptsInput(BuildContext context) =>
      ModalRoute.of(context)?.isCurrent != false &&
      (!StudentPage.isInScope(context) || StudentPage.acceptsInput(context));

  @override
  State<QuestionShortcuts> createState() => _QuestionShortcutsState();
}

class _QuestionShortcutsState extends State<QuestionShortcuts> {
  late final FocusScopeNode _scope;
  final _heldNavigationKeys = <LogicalKeyboardKey>{};

  @override
  void initState() {
    super.initState();
    _scope = FocusScopeNode(
      traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
      directionalTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
    );
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  /// Letter keys bound to choices A-D, in order.
  static const List<LogicalKeyboardKey> _choiceKeys = [
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyB,
    LogicalKeyboardKey.keyC,
    LogicalKeyboardKey.keyD,
  ];

  static const List<LogicalKeyboardKey> _digitKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
  ];

  static const List<LogicalKeyboardKey> _numpadKeys = [
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
  ];

  static final Map<ShortcutActivator, Intent> _bindings = {
    for (var i = 0; i < _choiceKeys.length; i++) ...{
      SingleActivator(_choiceKeys[i], includeRepeats: false):
          _SelectChoiceIntent(i),
      SingleActivator(_digitKeys[i], includeRepeats: false):
          _SelectChoiceIntent(i),
      SingleActivator(_numpadKeys[i], includeRepeats: false):
          _SelectChoiceIntent(i),
      SingleActivator(_choiceKeys[i], shift: true, includeRepeats: false):
          _EliminateChoiceIntent(i),
    },
    const SingleActivator(LogicalKeyboardKey.keyM, includeRepeats: false):
        const _MarkIntent(),
    const SingleActivator(LogicalKeyboardKey.arrowLeft, includeRepeats: false):
        const _PrevIntent(),
    const SingleActivator(LogicalKeyboardKey.arrowRight, includeRepeats: false):
        const _NextIntent(),
  };

  bool _hasChoice(int index) => index < widget.labels.length;

  KeyEventResult _onKey(BuildContext context, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent || event is KeyDownEvent) {
      _heldNavigationKeys.remove(key);
    } else if (event is KeyRepeatEvent && _heldNavigationKeys.contains(key)) {
      return KeyEventResult.handled;
    }
    return _enter(context, event);
  }

  KeyEventResult _enter(BuildContext context, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event is KeyRepeatEvent || !QuestionShortcuts.acceptsInput(context)) {
      return KeyEventResult.handled;
    }
    final action = widget.onPrimary;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (action == null ||
        focused == null ||
        Actions.maybeFind<ActivateIntent>(focused) != null ||
        Actions.maybeFind<ButtonActivateIntent>(focused) != null ||
        (editingText &&
            focused.findAncestorWidgetOfExactType<SprInput>() == null)) {
      return KeyEventResult.ignored;
    }
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    bool enabled() => !editingText && QuestionShortcuts.acceptsInput(context);
    return Shortcuts(
      shortcuts: _bindings,
      child: Actions(
        actions: <Type, Action<Intent>>{
          _SelectChoiceIntent: _GatedAction<_SelectChoiceIntent>(
            enabled: (i) =>
                enabled() &&
                widget.onSelect != null &&
                widget.choicesInteractive &&
                _hasChoice(i.index),
            run: (i) => widget.onSelect!(widget.labels[i.index]),
          ),
          _EliminateChoiceIntent: _GatedAction<_EliminateChoiceIntent>(
            enabled: (i) =>
                enabled() &&
                widget.onEliminate != null &&
                widget.choicesInteractive &&
                _hasChoice(i.index),
            run: (i) => widget.onEliminate!(widget.labels[i.index]),
          ),
          _MarkIntent: _GatedAction<_MarkIntent>(
            enabled: (_) => enabled() && widget.onMark != null,
            run: (_) => widget.onMark!(),
          ),
          _PrevIntent: _GatedAction<_PrevIntent>(
            enabled: (_) => enabled() && widget.onPrev != null,
            run: (_) {
              _heldNavigationKeys.add(LogicalKeyboardKey.arrowLeft);
              widget.onPrev!();
            },
          ),
          _NextIntent: _GatedAction<_NextIntent>(
            enabled: (_) => enabled() && widget.onNext != null,
            run: (_) {
              _heldNavigationKeys.add(LogicalKeyboardKey.arrowRight);
              widget.onNext!();
            },
          ),
        },
        child: FocusScope(
          node: _scope,
          autofocus: true,
          onKeyEvent: (_, event) => _onKey(context, event),
          child: widget.child,
        ),
      ),
    );
  }
}
