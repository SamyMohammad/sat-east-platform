import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/errors/supabase_error_mapper.dart';
import 'package:sat_east_client/core/supabase/edge_caller.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Asks the `api` Edge Function to send a payment email after an action has
/// already succeeded. The server decides recipients and content and sends each
/// email once; callers treat a failure as non-fatal.
class PaymentNotifyRemoteDataSource {
  PaymentNotifyRemoteDataSource(this._edge);

  final EdgeCaller _edge;

  Future<Result<void>> notify(String orderId, PaymentEmailEvent event) async {
    try {
      await _edge('notify-payment', {
        'order_id': orderId,
        'event': event.wireName,
      });
      return const Success(null);
    } on FunctionException catch (e) {
      return Failure(mapFunctionException(e));
    } on Object catch (e) {
      return Failure(mapUnknownError(e));
    }
  }
}
