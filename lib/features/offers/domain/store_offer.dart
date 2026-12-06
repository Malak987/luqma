class StoreOffer {
  const StoreOffer({
    required this.id,
    required this.storeId,
    required this.storeNameAr,
    required this.storeNameEn,
    required this.titleAr,
    required this.titleEn,
    required this.startsAt,
    required this.endsAt,
    required this.discountPercentage,
    required this.isFreeDelivery,
    required this.isActive,
    required this.isRunning,
    this.remainingUsage,
  });

  final String id, storeId, storeNameAr, storeNameEn, titleAr, titleEn;
  final DateTime startsAt, endsAt;
  final num discountPercentage;
  final bool isFreeDelivery, isActive, isRunning;
  final int? remainingUsage;

  bool isAvailableAt(DateTime now) =>
      isActive && isRunning &&
      !now.isBefore(startsAt) && now.isBefore(endsAt) &&
      (remainingUsage == null || remainingUsage! > 0) &&
      (discountPercentage > 0 || isFreeDelivery);

  /// Preview against the cart subtotal. Checkout supplies the actual discount.
  num estimatedDiscount(num subTotal) =>
      (subTotal * discountPercentage).round() / 100;

  bool belongsTo(String? store) => store?.toLowerCase() == storeId.toLowerCase();
  String storeName(bool arabic) =>
      _localized(arabic ? storeNameAr : storeNameEn, arabic ? storeNameEn : storeNameAr);
  String title(bool arabic) =>
      _localized(arabic ? titleAr : titleEn, arabic ? titleEn : titleAr);

  String _localized(String preferred, String fallback) =>
      preferred.isNotEmpty ? preferred : fallback;
}
