/// How a student pays by manual transfer (`orders.payment_method`).
enum PaymentMethod {
  instapay('instapay'),
  wallet('wallet');

  const PaymentMethod(this.wireName);

  /// Value sent to and returned by the server.
  final String wireName;

  static PaymentMethod? tryParse(String? value) {
    for (final method in values) {
      if (method.wireName == value) return method;
    }
    return null;
  }
}
