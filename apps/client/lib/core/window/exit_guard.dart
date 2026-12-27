/// Coordinates cancelable app exits for the currently active screen.
final class ExitGuard {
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
    if (_promptOpen) return false;
    final confirm = _confirm;
    if (confirm == null) return true;

    _promptOpen = true;
    try {
      return await confirm();
    } finally {
      _promptOpen = false;
    }
  }
}
