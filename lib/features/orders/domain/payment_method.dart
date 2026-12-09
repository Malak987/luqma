/// Checkout/order payment method as defined by the backend contract.
///
/// Values are the authoritative wire values for `POST /api/Order/Checkout`
/// and the `paymentMethod` field returned by order responses.
enum PaymentMethod {
  cash(0),
  instaPay(1);

  const PaymentMethod(this.value);

  /// Backend wire value.
  final int value;

  static PaymentMethod? fromValue(Object? value) => switch (value) {
        final int v when v == cash.value => cash,
        final int v when v == instaPay.value => instaPay,
        _ => null,
      };
}
