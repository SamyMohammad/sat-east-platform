import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';

/// The fields of the transfer details form.
enum TransferField {
  instapayIpa,
  instapayReceiverName,
  walletNumber,
  walletProvider,
  walletReceiverName,
}

/// Where students send the money (`settings.payment_methods`), both methods
/// always present; values may be empty until the teacher fills them in.
class TransferDetails extends Equatable {
  const TransferDetails({required this.instapay, required this.wallet});

  static const empty = TransferDetails(
    instapay: InstapayReceiver(ipa: '', receiverName: ''),
    wallet: WalletReceiver(number: '', provider: '', receiverName: ''),
  );

  /// Mirrors the server limit (`private.valid_payment_methods`).
  static const maxFieldLength = 100;

  final InstapayReceiver instapay;
  final WalletReceiver wallet;

  String valueOf(TransferField field) => switch (field) {
    TransferField.instapayIpa => instapay.ipa,
    TransferField.instapayReceiverName => instapay.receiverName,
    TransferField.walletNumber => wallet.number,
    TransferField.walletProvider => wallet.provider,
    TransferField.walletReceiverName => wallet.receiverName,
  };

  TransferDetails withValue(TransferField field, String value) =>
      TransferDetails(
        instapay: InstapayReceiver(
          ipa: field == TransferField.instapayIpa ? value : instapay.ipa,
          receiverName: field == TransferField.instapayReceiverName
              ? value
              : instapay.receiverName,
        ),
        wallet: WalletReceiver(
          number: field == TransferField.walletNumber ? value : wallet.number,
          provider: field == TransferField.walletProvider
              ? value
              : wallet.provider,
          receiverName: field == TransferField.walletReceiverName
              ? value
              : wallet.receiverName,
        ),
      );

  /// Every value is trimmed before it is sent.
  TransferDetails trimmed() => TransferDetails(
    instapay: InstapayReceiver(
      ipa: instapay.ipa.trim(),
      receiverName: instapay.receiverName.trim(),
    ),
    wallet: WalletReceiver(
      number: wallet.number.trim(),
      provider: wallet.provider.trim(),
      receiverName: wallet.receiverName.trim(),
    ),
  );

  /// UX check mirroring the server: each value at most [maxFieldLength].
  bool get isValid => TransferField.values.every(
    (field) => valueOf(field).trim().length <= maxFieldLength,
  );

  @override
  List<Object?> get props => [instapay, wallet];
}
