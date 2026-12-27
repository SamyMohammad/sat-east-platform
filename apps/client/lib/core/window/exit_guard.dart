/// Coordinates cancelable app exits for the currently active screen.
final class ExitGuard {
  /// `restore` brings the window back before a question is shown, since a
  /// minimised window would hide it. Its failures go to `onRestoreError` and
  /// never skip the question.
  ExitGuard({this._restore, this._onRestoreError});

  final Future<void> Function()? _restore;
  final void Function(Object error, StackTrace stack)? _onRestoreError;
  Future<bool> Function()? _confirm;
  bool _promptOpen = false;

  /// Registers the active screen and returns a callback to unregister it.
  void Function() register(Future<bool> Function() confirm) {
    Future<bool> registration() => confirm();
    _confirm = registration;
    return () {
      if (identical(_confirm, registration)) _confirm = null;
    };
  }

  Future<bool> canExit() async {
    if (_promptOpen) {
      if (_confirm != null) await _bringForward();
      return false;
    }
    if (_confirm == null) return true;

    _promptOpen = true;
    try {
      await _bringForward();
      final confirm = _confirm;
      return confirm == null || await confirm();
    } finally {
      _promptOpen = false;
    }
  }

  Future<void> _bringForward() async {
    try {
      await _restore?.call();
    } on Object catch (error, stack) {
      _onRestoreError?.call(error, stack);
    }
  }
}
