/// Where to send a student after auth (PAY-02). Only the checkout page is a
/// valid target, so a crafted `from` / `next` value cannot redirect elsewhere.
final RegExp _checkoutPath = RegExp(r'^/catalogue/[a-z0-9-]+/buy$');

const _signInPath = '/sign-in';

/// Returns [raw] when it is a checkout path (`/catalogue/<slug>/buy`), else
/// null. Rejects schemes, `//host`, `..`, extra segments, query and fragment.
String? safeReturnPath(String? raw) =>
    raw != null && _checkoutPath.hasMatch(raw) ? raw : null;

/// The boot location for a page opened from an email-confirmation link that
/// carries `?next=<checkout path>`; null when there is no valid `next`.
String? initialLocationFor(Uri base) {
  final next = safeReturnPath(base.queryParameters['next']);
  return next == null ? null : withReturnTo(_signInPath, next);
}

/// [path] with `?from=<returnTo>` when [returnTo] is a valid checkout path.
String withReturnTo(String path, String? returnTo) {
  final safe = safeReturnPath(returnTo);
  if (safe == null) return path;
  return Uri(path: path, queryParameters: {'from': safe}).toString();
}
