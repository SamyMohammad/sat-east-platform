import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/router/shell_chrome.dart';

String? visibleLeafPath(GoRouter? router) {
  final matches = router?.routerDelegate.currentConfiguration;
  return matches == null || matches.isEmpty
      ? null
      : matches.last.matchedLocation;
}

bool get editingText {
  final context = FocusManager.instance.primaryFocus?.context;
  return context != null &&
      (context.widget is EditableText ||
          context.findAncestorWidgetOfExactType<EditableText>() != null);
}

void navigateBack(
  GoRouter router,
  BackTarget? target, {
  required bool blocked,
}) {
  if (blocked || target == null) return;
  final leaf = router.routerDelegate.currentConfiguration.lastOrNull;
  if (leaf is ImperativeRouteMatch && router.canPop()) {
    router.pop();
  } else {
    router.go(target.location);
  }
}

/// Tracks pageless overlays on the navigator this observer is attached to.
class RouteOverlayObserver extends NavigatorObserver {
  Route<dynamic>? _top;

  bool get blocked => switch (_top) {
    final route? => route.settings is! Page<dynamic>,
    null => false,
  };

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    if (topRoute.navigator == navigator) _top = topRoute;
  }
}

class StudentShortcuts extends StatefulWidget {
  const StudentShortcuts({
    required this.router,
    required this.blocked,
    required this.child,
    super.key,
    this.onDestinationSelected,
  });

  final GoRouter router;
  final bool Function() blocked;
  final Widget child;
  final ValueChanged<int>? onDestinationSelected;

  @override
  State<StudentShortcuts> createState() => _StudentShortcutsState();
}

class _StudentShortcutsState extends State<StudentShortcuts> {
  static const List<LogicalKeyboardKey> _sectionKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
  ];

  late final bool _desktopShortcuts = Env.isNativeDesktop;

  @override
  void initState() {
    super.initState();
    if (!_desktopShortcuts) return;
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void dispose() {
    if (_desktopShortcuts) {
      FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    }
    super.dispose();
  }

  bool get _active => ModalRoute.of(context)?.isCurrent == true;

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !_active || widget.blocked()) {
      return KeyEventResult.ignored;
    }
    final path = visibleLeafPath(widget.router);
    if (path == null) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.browserBack ||
        (key == LogicalKeyboardKey.arrowLeft &&
            keyboard.isAltPressed &&
            !keyboard.isControlPressed &&
            !keyboard.isShiftPressed &&
            !keyboard.isMetaPressed &&
            !editingText)) {
      final target = backTarget(path);
      if (target == null) return KeyEventResult.ignored;
      navigateBack(widget.router, target, blocked: false);
      return KeyEventResult.handled;
    }
    final section = _sectionKeys.indexOf(key);
    final select = widget.onDestinationSelected;
    if (section >= 0 &&
        select != null &&
        keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed &&
        !keyboard.isMetaPressed &&
        shellChromeFor(path).showNavigation) {
      select(section);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onPointer(PointerEvent event) {
    if (event is! PointerDownEvent ||
        event.kind != PointerDeviceKind.mouse ||
        (event.buttons & kBackMouseButton) == 0 ||
        !_active ||
        widget.blocked()) {
      return;
    }
    final path = visibleLeafPath(widget.router);
    if (path != null) {
      navigateBack(widget.router, backTarget(path), blocked: false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
