/// UX-only bounds for the checkout forms. The server re-validates everything
/// and stays authoritative (students cannot read `settings`).
abstract final class PaymentLimits {
  static const referenceMin = 4;
  static const referenceMax = 64;
  static const senderMin = 3;
  static const senderMax = 64;

  /// Default of the `test_date_max_days` setting (migration lane1b). The real
  /// value may differ; the server rejects dates outside its own range.
  static const testDateMaxDaysDefault = 548;
}
