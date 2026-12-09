/// Mirrors the `public.order_status` enum.
enum OrderStatus {
  awaitingPayment('awaiting_payment'),
  underReview('under_review'),
  approved('approved'),
  rejected('rejected'),
  expired('expired'),
  refunded('refunded'),
  cancelled('cancelled');

  const OrderStatus(this.wireName);

  final String wireName;

  /// An order that blocks a new one for the same course.
  bool get isOpen =>
      this == awaitingPayment || this == underReview || this == rejected;

  static OrderStatus? tryParse(String? value) {
    for (final status in values) {
      if (status.wireName == value) return status;
    }
    return null;
  }
}
