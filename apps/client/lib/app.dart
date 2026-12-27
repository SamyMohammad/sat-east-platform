import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/router/auth_refresh.dart';
import 'package:sat_east_client/core/router/return_path.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_scope.dart';
import 'package:sat_east_client/core/theme/app_motion.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/theme_mode_cubit.dart';
import 'package:sat_east_client/core/window/exit_guard.dart';
import 'package:sat_east_client/core/window/windows_window.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';

class App extends StatefulWidget {
  /// [auth] is the app-wide session cubit (`main.dart` passes it from DI).
  /// Without it there is no sign-in guard, which keeps shell tests simple.
  const App({
    super.key,
    this.auth,
    this.themeMode,
    this.secureScreen,
    this.reporter = const NoopErrorReporter(),
  });

  final AuthCubit? auth;
  final ThemeModeCubit? themeMode;

  /// Capture protection for signed-in students (SEC-03/05); optional in tests.
  final SecureScreenCubit? secureScreen;

  /// Receives failed deferred route loads (ADR-011).
  final ErrorReporter reporter;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  // Owned here so its stream subscription is cancelled with the app.
  late final GoRouterRefreshStream? _refresh = widget.auth == null
      ? null
      : GoRouterRefreshStream(widget.auth!.stream);
  late final GoRouter _router = createRouter(
    initialLocation: initialLocationFor(Uri.base),
    auth: widget.auth,
    refresh: _refresh,
    reporter: widget.reporter,
  );
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    widget.secureScreen?.bindRoute(
      () => _router.routerDelegate.currentConfiguration.uri.path,
    );
    // Revocation check when the app comes back to the foreground.
    _lifecycle = AppLifecycleListener(
      onExitRequested: WindowsWindow.isSupported ? _onExitRequested : null,
      onResume: () {
        unawaited(widget.auth?.checkDevice());
        // Windows: the window regained focus, so confirm protection is
        // still in force (SEC-13).
        widget.secureScreen?.recheck();
      },
    );
    unawaited(_syncTitleBar(widget.themeMode?.state ?? ThemeMode.system));
  }

  @override
  void didUpdateWidget(covariant App oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.themeMode != widget.themeMode) {
      unawaited(_syncTitleBar(widget.themeMode?.state ?? ThemeMode.system));
    }
  }

  Future<void> _syncTitleBar(ThemeMode mode) async {
    if (!WindowsWindow.isSupported || !getIt.isRegistered<WindowsWindow>()) {
      return;
    }
    final reporter = widget.reporter;
    try {
      await getIt<WindowsWindow>().setTitleBarDark(
        dark: switch (mode) {
          ThemeMode.system => null,
          ThemeMode.light => false,
          ThemeMode.dark => true,
        },
      );
    } on Object catch (error, stack) {
      unawaited(
        reporter.captureError(error, stack, hint: 'Title bar theme'),
      );
    }
  }

  Future<AppExitResponse> _onExitRequested() async {
    if (!getIt.isRegistered<ExitGuard>()) return AppExitResponse.exit;
    final reporter = widget.reporter;
    try {
      return await getIt<ExitGuard>().canExit()
          ? AppExitResponse.exit
          : AppExitResponse.cancel;
    } on Object catch (error, stack) {
      unawaited(
        reporter.captureError(error, stack, hint: 'Confirm app exit'),
      );
      return AppExitResponse.exit;
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _router.dispose();
    _refresh?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = widget.themeMode;
    final app = themeMode == null
        ? _materialApp(ThemeMode.system)
        : BlocConsumer<ThemeModeCubit, ThemeMode>(
            bloc: themeMode,
            listener: (context, mode) => unawaited(_syncTitleBar(mode)),
            builder: (context, mode) => _materialApp(mode),
          );
    final auth = widget.auth;
    final withAuth = auth == null
        ? app
        : BlocProvider<AuthCubit>.value(value: auth, child: app);
    final secureScreen = widget.secureScreen;
    return secureScreen == null
        ? withAuth
        : SecureScreenScope(cubit: secureScreen, child: withAuth);
  }

  Widget _materialApp(ThemeMode mode) => MaterialApp.router(
    title: 'Abdelrahman Elmenshawy | SAT & EST Math',
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: mode,
    themeAnimationDuration: AppMotion.resolve(context, AppMotion.state),
    themeAnimationStyle: AppMotion.reduced(context)
        ? AnimationStyle.noAnimation
        : null,
    themeAnimationCurve: AppMotion.standard,
    routerConfig: _router,
  );
}
