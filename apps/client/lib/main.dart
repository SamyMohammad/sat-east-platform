import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';
import 'package:sat_east_client/app.dart';
import 'package:sat_east_client/core/analytics/analytics_factory.dart';
import 'package:sat_east_client/core/attempts/pending_answers.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/licenses/windows_licenses.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/observability/sentry_error_reporter.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/storage/local_storage.dart';
import 'package:sat_east_client/core/theme/theme_mode_cubit.dart';
import 'package:sat_east_client/features/auth/data/datasources/device_id_store.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_cache_boxes.dart';
import 'package:sat_east_client/startup.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  if (Env.sentryDsn.isEmpty) {
    const reporter = NoopErrorReporter();
    await runStartup(reporter: reporter, start: () => _start(reporter));
    return;
  }
  const reporter = SentryErrorReporter();
  try {
    // Sentry wraps the whole start-up so early and uncaught errors are
    // reported.
    await SentryFlutter.init(
      (options) => configureSentry(
        options,
        dsn: Env.sentryDsn,
        environment: Env.flavor.name,
        release: Env.sentryRelease,
      ),
      appRunner: () =>
          runStartup(reporter: reporter, start: () => _start(reporter)),
    );
  } on Object catch (error, stack) {
    // Sentry itself failed to start: show that on screen too.
    await runStartup(
      reporter: reporter,
      start: () async => Error.throwWithStackTrace(error, stack),
    );
  }
}

/// Everything that must happen before the app can be shown.
Future<Widget> _start(ErrorReporter errorReporter) async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isConfigured) {
    throw StateError(
      'Missing Supabase config. Run with '
      '--dart-define-from-file=env/<flavor>.json',
    );
  }

  if (Env.isWindowsApp) registerWindowsLicenses(reporter: errorReporter);

  await initLocalStorage();
  final deviceBox = await Hive.openBox<String>('device');
  final settingsBox = await _openSettingsBox();
  final pendingAnswersBox = await _openPendingAnswersBox();
  // No notes cache on Windows (SEC-13): files there are easy to copy, and the
  // app already runs without the cache.
  final withNotesCache = usesNotesCache();
  if (withNotesCache) {
    // The first notes cache held clean copies: remove it first.
    await deleteLegacyNotesBoxes(errorReporter);
  }
  final notesCacheBoxes = withNotesCache
      ? await _openNotesCacheBoxes(errorReporter)
      : null;
  // The install id is read from the same box DI uses, so it equals the
  // fingerprint register-device stores. The server checks it (docs/07 §8).
  final deviceHeaders = await DeviceIdStore(deviceBox).requestHeaders();
  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabasePublishableKey,
    headers: deviceHeaders,
  );
  final analytics = await createAnalytics(
    projectToken: Env.posthogKey,
    host: Env.posthogHost,
    reporter: errorReporter,
  );
  configureDependencies(
    errorReporter: errorReporter,
    analytics: analytics,
    deviceBox: deviceBox,
    settingsBox: settingsBox,
    pendingAnswersBox: pendingAnswersBox,
    notesPdfBox: notesCacheBoxes?.bytes,
    notesPdfIndexBox: notesCacheBoxes?.index,
  );
  getIt<PendingAnswers>().pruneOlderThan(
    DateTime.now().subtract(const Duration(days: 7)),
  );
  unawaited(getIt<AuthCubit>().start());
  getIt<SecureScreenCubit>().start();

  return App(
    auth: getIt<AuthCubit>(),
    themeMode: getIt<ThemeModeCubit>(),
    secureScreen: getIt<SecureScreenCubit>(),
    reporter: getIt<ErrorReporter>(),
  );
}

/// Only the theme preference lives here, so a corrupt box is reset (the theme
/// falls back to System) rather than blocking startup.
Future<Box<String>> _openSettingsBox() async {
  try {
    return await Hive.openBox<String>('settings');
  } on Object {
    await Hive.deleteBoxFromDisk('settings');
    return Hive.openBox<String>('settings');
  }
}

/// Unsent quiz/homework answers (R4a). A corrupt box is reset like settings:
/// losing the outbox is better than blocking startup.
Future<Box<String>> _openPendingAnswersBox() async {
  try {
    return await Hive.openBox<String>('pending_answers');
  } on Object {
    await Hive.deleteBoxFromDisk('pending_answers');
    return Hive.openBox<String>('pending_answers');
  }
}

/// Notes PDF cache (P5). A corrupt cache is reset like settings; the two boxes
/// are reset together so the index never outlives its bytes. Unlike settings, a
/// second failure (IndexedDB unavailable, e.g. a private window) is reported
/// and the app starts without the cache: notes then always download.
Future<({LazyBox<Uint8List> bytes, Box<String> index})?> _openNotesCacheBoxes(
  ErrorReporter reporter,
) async {
  Future<({LazyBox<Uint8List> bytes, Box<String> index})> open() async => (
    // Evicted PDFs are large, so compact the file after any deletion rather
    // than Hive's default count threshold (no-op on web, IndexedDB).
    bytes: await Hive.openLazyBox<Uint8List>(
      notesPdfBoxName,
      compactionStrategy: (entries, deleted) => deleted > 0,
    ),
    index: await Hive.openBox<String>(notesPdfIndexBoxName),
  );
  try {
    return await open();
  } on Object {
    try {
      await Hive.deleteBoxFromDisk(notesPdfBoxName);
      await Hive.deleteBoxFromDisk(notesPdfIndexBoxName);
      return await open();
    } on Object catch (error, stack) {
      await reporter.captureError(error, stack, hint: 'Open notes cache');
      return null;
    }
  }
}
