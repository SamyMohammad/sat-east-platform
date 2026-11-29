import 'package:equatable/equatable.dart';

/// Capture-protection state. The flags are independent, so this is one value
/// class rather than a sealed union.
final class SecureScreenState extends Equatable {
  const SecureScreenState({
    this.enabled = false,
    this.obscured = false,
    this.watermark,
  });

  /// A student is signed in, so protection applies.
  final bool enabled;

  /// Protected content must be hidden right now.
  final bool obscured;

  /// `name · SHORTID` for the question watermark; null when disabled.
  final String? watermark;

  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [enabled, obscured, watermark];
}
