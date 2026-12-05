import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/cart/domain/entities/delivery_quote.dart';

void main() {
  test('base fee covers 3 km and each started extra kilometre adds EGP 10', () {
    const fees = {0: 30, 2999: 30, 3000: 30, 3001: 40, 4000: 40, 4001: 50};
    for (final entry in fees.entries) {
      final quote = DeliveryQuote(
        distanceMeters: entry.key,
        duration: const Duration(minutes: 12),
        baseFee: 30,
      );
      expect(quote.estimatedFee, entry.value, reason: '${entry.key} metres');
    }
  });

  test('missing base fee keeps the quote unpriced', () {
    const quote = DeliveryQuote(
      distanceMeters: 4000, duration: Duration(minutes: 12), baseFee: null,
    );
    expect(quote.estimatedFee, isNull);
  });
}
