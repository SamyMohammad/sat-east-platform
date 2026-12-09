import 'package:equatable/equatable.dart';

/// Where the student sends the money (`settings.payment_methods[method]`).
/// Values come from the teacher's settings and may still be empty.
sealed class Receiver extends Equatable {
  const Receiver({required this.receiverName});

  final String receiverName;

  /// False while the teacher has not filled in the transfer details.
  bool get isConfigured;
}

final class InstapayReceiver extends Receiver {
  const InstapayReceiver({required this.ipa, required super.receiverName});

  final String ipa;

  @override
  bool get isConfigured =>
      ipa.trim().isNotEmpty && receiverName.trim().isNotEmpty;

  @override
  List<Object?> get props => [ipa, receiverName];
}

final class WalletReceiver extends Receiver {
  const WalletReceiver({
    required this.number,
    required this.provider,
    required super.receiverName,
  });

  final String number;
  final String provider;

  @override
  bool get isConfigured =>
      number.trim().isNotEmpty && receiverName.trim().isNotEmpty;

  @override
  List<Object?> get props => [number, provider, receiverName];
}
