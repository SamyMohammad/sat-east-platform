import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/router/student_page.dart';
import 'package:sat_east_client/core/router/student_shortcuts.dart';

/// Refreshes retained route content when its page becomes the visible leaf.
class RouteRefreshListener extends StatefulWidget {
  const RouteRefreshListener({
    required this.location,
    required this.onRefresh,
    required this.child,
    super.key,
    this.refreshOnReselect = false,
    this.refreshOnReveal = true,
    this.onResume,
  });

  final String location;
  final VoidCallback onRefresh;
  final Widget child;
  final bool refreshOnReselect;
  final bool refreshOnReveal;

  /// Called when the app returns to the foreground while this page is shown.
  final VoidCallback? onResume;

  @override
  State<RouteRefreshListener> createState() => _RouteRefreshListenerState();
}

class _RouteRefreshListenerState extends State<RouteRefreshListener> {
  GoRouter? _router;
  bool _visible = false;
  bool _refreshScheduled = false;

  late final bool _desktopShortcuts = Env.isNativeDesktop;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (widget.onResume != null) {
      _lifecycle = AppLifecycleListener(
        onResume: () {
          if (_isVisible) widget.onResume?.call();
        },
      );
    }
    if (_desktopShortcuts) {
      FocusManager.instance.addEarlyKeyEventHandler(_onKey);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (identical(router, _router)) return;
    _removeListeners();
    _router = router;
    _visible = _isVisible;
    router?.routerDelegate.addListener(_routeChanged);
    router?.routeInformationProvider.addListener(_navigationRequested);
  }

  // The delegate leaf includes pushed pages, unlike the reported URL.
  bool get _isVisible => visibleLeafPath(_router) == widget.location;

  KeyEventResult _onKey(KeyEvent event) {
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.f5 ||
            (key == LogicalKeyboardKey.keyR && keyboard.isControlPressed)) &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed &&
        _isVisible &&
        StudentPage.acceptsInput(context)) {
      widget.onRefresh();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _routeChanged() {
    final visible = _isVisible;
    if (widget.refreshOnReveal && visible && !_visible) _scheduleRefresh();
    _visible = visible;
  }

  void _navigationRequested() {
    // An unchanged route does not notify the delegate on tab re-selection.
    if (widget.refreshOnReselect &&
        _visible &&
        _router?.routeInformationProvider.value.uri.path == widget.location) {
      _scheduleRefresh();
    }
  }

  void _scheduleRefresh() {
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (mounted && _isVisible) widget.onRefresh();
    });
  }

  void _removeListeners() {
    _router?.routerDelegate.removeListener(_routeChanged);
    _router?.routeInformationProvider.removeListener(_navigationRequested);
  }

  @override
  void dispose() {
    if (_desktopShortcuts) {
      FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    }
    _lifecycle?.dispose();
    _removeListeners();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
