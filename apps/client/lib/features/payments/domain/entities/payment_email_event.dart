/// Which payment email the server should send (docs/07 `notify-payment`).
enum PaymentEmailEvent {
  /// A student submitted proof: the teacher is told.
  requested,

  /// A reviewer approved: the student gets the receipt.
  approved,

  /// A reviewer rejected: the student gets the reason.
  rejected;

  String get wireName => name;
}
