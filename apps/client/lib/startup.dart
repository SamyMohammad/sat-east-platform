import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/app_status_frame.dart';

/// Runs the app that [start] builds. A failed start must be visible: the
/// Windows window only appears on the first frame, so without one the process
/// would stay alive and hidden. The failure is reported and [StartupErrorApp]
/// is shown, without waiting for the report to be sent.
Future<void> runStartup({
  required ErrorReporter reporter,
  required Future<Widget> Function() start,
  void Function(Widget app) run = runApp,
}) async {
  final Widget app;
  try {
    app = await start();
  } on Object catch (error, stack) {
    // Without a Sentry DSN the reporter does nothing.
    if (kDebugMode) debugPrint('Start-up failed: $error\n$stack');
    run(const StartupErrorApp());
    await reporter.captureError(error, stack, hint: 'App start-up');
    return;
  }
  run(app);
}

/// Shown instead of the app when start-up fails. It needs nothing that
/// start-up creates (DI, storage, Supabase). No retry button: start-up is not
/// safe to run twice.
class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Elmenshawy Math',
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.s4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppSize.authCard),
              child: const AppStatusFrame(
                icon: AppIcons.error,
                title: "The app couldn't start",
                message:
                    'Close the app and open it again. If this keeps happening, '
                    'contact your teacher.',
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
