import 'dart:async';

import 'package:flutter/material.dart';

import 'package:sat_east_client/core/presentation/learning_copy.dart';
import 'package:sat_east_client/core/window/exit_guard.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/app_overlays.dart';

/// Hands the router a callback that asks whether a timed screen may be left.
typedef LeaveSink = void Function(Future<bool> Function() confirmLeave);

/// Asks before a running quiz or mock module is left, for both the route's
/// `onExit` and a window close ([exitGuard]).
///
/// It asks only while [isActive]; at most one question is open, and a second
/// attempt meanwhile is refused. The question closes itself (staying put) when
/// the run stops being active, for example on time-up.
class TimedLeaveGuard extends StatefulWidget {
  const TimedLeaveGuard({
    required this.title,
    required this.isActive,
    required this.isSaved,
    required this.changes,
    required this.child,
    super.key,
    this.onConfirmLeave,
    this.exitGuard,
  });

  final String title;

  /// Read at the moment of leaving, never cached.
  final bool Function() isActive;

  /// True when nothing is waiting to reach the server.
  final bool Function() isSaved;

  /// Fires whenever [isActive] or [isSaved] may have changed.
  final Stream<Object?> changes;

  /// Receives the check the route's `onExit` calls.
  final LeaveSink? onConfirmLeave;

  /// Null where the app cannot be asked about closing (tests, web).
  final ExitGuard? exitGuard;

  final Widget child;

  @override
  State<TimedLeaveGuard> createState() => _TimedLeaveGuardState();
}

class _TimedLeaveGuardState extends State<TimedLeaveGuard> {
  StreamSubscription<Object?>? _changes;
  VoidCallback? _unregister;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    widget.onConfirmLeave?.call(_confirm);
    _changes = widget.changes.listen((_) => _sync());
    _sync();
  }

  /// Keeps the window-close registration to the time the run is active.
  void _sync() {
    if (widget.isActive()) {
      _unregister ??= widget.exitGuard?.register(_confirm);
    } else {
      _unregister?.call();
      _unregister = null;
    }
  }

  Future<bool> _confirm() async {
    if (!mounted || !widget.isActive()) return true;
    if (_asking) return false;
    _asking = true;
    try {
      final leave = await showAppDialog<bool>(
        context: context,
        builder: (_) => _LeavePrompt(
          title: widget.title,
          isActive: () => mounted && widget.isActive(),
          isSaved: widget.isSaved,
          changes: widget.changes,
        ),
      );
      return leave ?? false;
    } finally {
      _asking = false;
    }
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    _unregister?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LeavePrompt extends StatefulWidget {
  const _LeavePrompt({
    required this.title,
    required this.isActive,
    required this.isSaved,
    required this.changes,
  });

  final String title;
  final bool Function() isActive;
  final bool Function() isSaved;
  final Stream<Object?> changes;

  @override
  State<_LeavePrompt> createState() => _LeavePromptState();
}

class _LeavePromptState extends State<_LeavePrompt> {
  StreamSubscription<Object?>? _changes;

  @override
  void initState() {
    super.initState();
    _changes = widget.changes.listen((_) => _refresh());
    // It may have ended between the request and this first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _closeIfOver());
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _closeIfOver();
  }

  void _closeIfOver() {
    if (!mounted || widget.isActive()) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    if (route.isCurrent) {
      Navigator.of(context).pop(false);
    } else {
      Navigator.of(context).removeRoute(route, false);
    }
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: widget.title,
    content: Text(
      widget.isSaved()
          ? LearningCopy.leaveSavedBody
          : LearningCopy.leaveUnsavedBody,
    ),
    // Nothing is autofocused: Enter never leaves by itself.
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text(LearningCopy.keepGoing),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(true),
        child: const Text(LearningCopy.leave),
      ),
    ],
  );
}
