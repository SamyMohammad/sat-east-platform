import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event.dart';

// A domain port keeps the cubit independent of Supabase.
// ignore: one_member_abstracts
abstract interface class CaptureEventRepository {
  /// Records [event] server-side (SEC-05). [route] is the app path only.
  Future<Result<void>> log(CaptureEvent event, {required String route});
}
