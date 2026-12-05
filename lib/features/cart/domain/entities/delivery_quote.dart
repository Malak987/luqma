/// A display estimate from the route and the store's published base fee.
class DeliveryQuote {
  const DeliveryQuote({
    required this.distanceMeters,
    required this.duration,
    required this.baseFee,
  });

  final int distanceMeters;
  final Duration duration;
  final num? baseFee;

  static const includedMeters = 3000;
  static const additionalKilometerFee = 10;

  num? get estimatedFee {
    final base = baseFee;
    if (base == null || !base.isFinite || base < 0) return null;
    final excess = distanceMeters - includedMeters;
    return base + (excess <= 0 ? 0 : (excess / 1000).ceil() * additionalKilometerFee);
  }
}
