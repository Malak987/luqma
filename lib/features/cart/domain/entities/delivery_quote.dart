/// A display estimate from the route and the store's published base fee.
class DeliveryQuote {
  const DeliveryQuote({
    required this.distanceMeters,
    this.duration,
    required this.baseFee,
  });

  final int distanceMeters;
  final Duration? duration;
  final num? baseFee;

  static const includedMeters = 3000;
  static const firstSurchargeLimitMeters = 4000;

  num? get estimatedFee {
    final base = baseFee;
    if (base == null || !base.isFinite || base < 0 || distanceMeters < 0) {
      return null;
    }
    if (distanceMeters <= includedMeters) return base;
    if (distanceMeters <= firstSurchargeLimitMeters) return base + 5;
    return base + 10;
  }
}
