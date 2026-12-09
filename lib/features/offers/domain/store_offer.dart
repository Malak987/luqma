class StoreOffer {
  const StoreOffer({
    required this.id,
    required this.storeId,
    required this.code,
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
    this.maxUsage,
    this.usedCount,
    this.remainingUsage,
    this.createdDateTime,
  });

  final String id, storeId, code, storeNameAr, storeNameEn, titleAr, titleEn;
  final DateTime startsAt, endsAt;
  final num discountPercentage;
  final bool isFreeDelivery, isActive, isRunning;
  final int? maxUsage, usedCount, remainingUsage;
  final DateTime? createdDateTime;

  bool get hasUsableCode => code.trim().isNotEmpty;

  bool isAvailableAt(DateTime now) =>
      isActive && isRunning &&
      hasUsableCode &&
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
