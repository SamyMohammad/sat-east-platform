/// Copy for routes whose code is downloaded on first visit (ADR-011).
abstract final class DeferredCopy {
  static const loading = 'Loading';
  static const errorTitle = "Couldn't open this page";
  static const errorBody = 'Check your connection and try again.';
}
