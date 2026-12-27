import 'package:equatable/equatable.dart';

/// Whether the platform has confirmed that capture protection is in force.
enum ProtectionStatus {
  /// The platform does not need to confirm (Android, iOS, web), or no student
  /// is signed in. Content shows as long as protection is not obscured.
  notRequired,

  /// Waiting for the first successful enable read-back (SEC-13).
  pending,

  /// The platform read the protection back as in force.
  confirmed,

  /// Enabling failed or the read-back showed no protection (SEC-13).
  failed,
}

/// Capture-protection state. The flags are independent, so this is one value
/// class rather than a sealed union.
final class SecureScreenState extends Equatable {
  const SecureScreenState({
    this.enabled = false,
    this.obscured = false,
    this.watermark,
    this.protection = ProtectionStatus.notRequired,
    this.failures = 0,
  });

  /// A student is signed in, so protection applies.
  final bool enabled;

  /// Protected content must be hidden right now.
  final bool obscured;

  /// `name · SHORTID` for the question watermark; null when disabled.
  final String? watermark;

  /// Fail-closed progress on platforms that must confirm protection.
  final ProtectionStatus protection;

  /// Failed enables in a row: the first one, then one per failed retry.
  final int failures;

  /// Two retries have failed, so the cover says what to try.
  bool get retriesKeepFailing => failures > 2;

  /// Paid content must not be painted: protection is not confirmed yet or
  /// could not be confirmed. Never true for teachers or signed-out screens.
  bool get contentBlocked =>
      enabled &&
      (protection == ProtectionStatus.pending ||
          protection == ProtectionStatus.failed);

  /// Protected content is under a cover, blocked or hidden, so neither it nor
  /// anything that acts on it may be used.
  bool get covered => contentBlocked || (enabled && obscured);

  SecureScreenState copyWith({
    bool? obscured,
    String? watermark,
    ProtectionStatus? protection,
    int? failures,
  }) => SecureScreenState(
    enabled: enabled,
    obscured: obscured ?? this.obscured,
    watermark: watermark ?? this.watermark,
    protection: protection ?? this.protection,
    failures: failures ?? this.failures,
  );

  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [
    enabled,
    obscured,
    watermark,
    protection,
    failures,
  ];
}
