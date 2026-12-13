import 'package:sat_east_client/features/payments/domain/entities/receiver.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';

/// Parses `{methods: {...}}` from `teacher_get_payment_settings` and
/// `teacher_save_payment_settings`. A missing method or key reads as empty
/// (not configured yet); a wrong type throws [FormatException].
TransferDetails transferDetailsFromJson(Object? raw) {
  if (raw is! Map) throw const FormatException('methods');
  final rawMethods = raw['methods'];
  // No `payment_methods` setting yet reads as not configured.
  if (rawMethods != null && rawMethods is! Map) {
    throw const FormatException('methods');
  }
  final methods = (rawMethods as Map?)?.cast<String, Object?>() ?? const {};
  final instapay = _object(methods, 'instapay');
  final wallet = _object(methods, 'wallet');
  return TransferDetails(
    instapay: InstapayReceiver(
      ipa: _text(instapay, 'ipa'),
      receiverName: _text(instapay, 'receiver_name'),
    ),
    wallet: WalletReceiver(
      number: _text(wallet, 'number'),
      provider: _text(wallet, 'provider'),
      receiverName: _text(wallet, 'receiver_name'),
    ),
  );
}

/// The `p_methods` argument of `teacher_save_payment_settings`: exactly the
/// keys `private.valid_payment_methods` accepts.
Map<String, Object?> transferDetailsToJson(TransferDetails details) => {
  'instapay': {
    'ipa': details.instapay.ipa,
    'receiver_name': details.instapay.receiverName,
  },
  'wallet': {
    'number': details.wallet.number,
    'provider': details.wallet.provider,
    'receiver_name': details.wallet.receiverName,
  },
};

Map<String, Object?> _object(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return const {};
  if (value is Map) return value.cast<String, Object?>();
  throw FormatException(key);
}

String _text(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return '';
  if (value is String) return value;
  throw FormatException(key);
}
