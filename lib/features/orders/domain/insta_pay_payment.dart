import 'package:equatable/equatable.dart';

import '../../../core/payments/insta_pay_destination.dart';

/// InstaPay details derived from backend order fields.
///
/// This is a convenience view over the order's payment destination and total;
/// it does not represent a backend-verified payment confirmation.
class InstaPayPayment extends Equatable {
  const InstaPayPayment({
    required this.storeId,
    required this.destination,
    required this.amountMinor,
  });

  final String storeId;
  final InstaPayDestination destination;
  final int amountMinor;

  static final _decimalEgp = RegExp(r'^(\\d+)(?:\\.(\d{1,2}))?$');

  String get amountToCopy =>
      '${amountMinor ~/ 100}.${(amountMinor % 100).toString().padLeft(2, '0')}';

  /// Builds a payment view from backend order fields. Returns null when the
  /// order does not carry usable InstaPay destination or amount data.
  static InstaPayPayment? fromOrder({
    required String? storeId,
    required String? instaPayNumber,
    required String? instaPayName,
    required String? instaPayPaymentLink,
    required num? totalAmount,
  }) {
    if (storeId == null || storeId.trim().isEmpty || totalAmount == null) {
      return null;
    }
    final destination = InstaPayDestination.tryParse(
      instaPayPaymentLink,
      recipient: instaPayNumber,
      recipientName: instaPayName,
    );
    if (destination == null) return null;
    final minor = _amountMinor(totalAmount);
    if (minor == null || minor <= 0) return null;
    return InstaPayPayment(
      storeId: storeId,
      destination: destination,
      amountMinor: minor,
    );
  }

  static int? _amountMinor(num total) {
    final decimal = _decimalEgp.firstMatch(total.toString());
    if (decimal == null) return null;
    final fraction = (decimal[2] ?? '').padRight(2, '0');
    return int.tryParse('${decimal[1]}$fraction');
  }

  bool matchesOrder(String? store, num? total) {
    if (store == null ||
        store.toLowerCase() != storeId.toLowerCase() ||
        amountMinor <= 0 ||
        total == null) {
      return false;
    }
    final minor = _amountMinor(total);
    return minor != null && minor == amountMinor;
  }

  @override
  List<Object> get props => [storeId, destination, amountMinor];
}
