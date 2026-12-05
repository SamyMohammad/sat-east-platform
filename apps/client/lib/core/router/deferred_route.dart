import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/presentation/deferred_copy.dart';
import 'package:sat_east_client/shared/widgets/app_progress.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';

/// Loads a deferred part of the app once (ADR-011). Concurrent calls share
/// one load; a failed load is reported to [ErrorReporter] and forgotten, so
/// the next call retries it.
class DeferredLoader {
  DeferredLoader(
    this._load, {
    this._reporter = const NoopErrorReporter(),
    this._hint = 'deferred load',
  });

  final Future<void> Function() _load;
  final ErrorReporter _reporter;
  final String _hint;
  Future<void>? _pending;
  bool _isLoaded = false;

  /// True once a load has completed; routes then build without a
  /// loading frame.
  bool get isLoaded => _isLoaded;

  Future<void> load() => _pending ??= _run();

  Future<void> _run() async {
    try {
      // Future.sync turns a synchronous throw into a failed future, so the
      // catch below runs after `load` has stored this future and can clear it.
      await Future<void>.sync(_load);
      _isLoaded = true;
    } catch (error, stack) {
      _pending = null;
      unawaited(_reporter.captureError(error, stack, hint: _hint));
      rethrow;
    }
  }
}

/// Builds a route from a deferred library: a loading state while [loader]
/// runs, an error with retry if it fails, then [builder].
class DeferredRoute extends StatefulWidget {
  const DeferredRoute({required this.loader, required this.builder, super.key});

  final DeferredLoader loader;
  final WidgetBuilder builder;

  @override
  State<DeferredRoute> createState() => _DeferredRouteState();
}

class _DeferredRouteState extends State<DeferredRoute> {
  /// Null when the library was already loaded at first build.
  Future<void>? _loaded;

  @override
  void initState() {
    super.initState();
    if (!widget.loader.isLoaded) _loaded = widget.loader.load();
  }

  void _retry() {
    final loaded = widget.loader.load();
    setState(() {
      _loaded = loaded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final loaded = _loaded;
    if (loaded == null) return widget.builder(context);
    return FutureBuilder<void>(
      future: loaded,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: ErrorRetry(
                title: DeferredCopy.errorTitle,
                message: DeferredCopy.errorBody,
                onRetry: _retry,
              ),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: AppProgress(label: DeferredCopy.loading)),
          );
        }
        return widget.builder(context);
      },
    );
  }
}
