import 'dart:ui';

class OfferTranslations {
  const OfferTranslations(this.locale);
  final Locale locale;
  bool get ar => locale.languageCode == 'ar';

  String get title => ar ? 'عروض وخصومات' : 'Offers and discounts';
  String get noOffer => ar ? 'بدون عرض' : 'No offer';
  String get choose => ar ? 'خصم على الطلب' : 'Order offers';
  String get apply => ar ? 'تطبيق العرض' : 'Apply offer';
  String get applied => ar ? 'العرض مُطبّق' : 'Offer applied';
  String get remove => ar ? 'إزالة العرض' : 'Remove offer';
  String get noEligible => ar
      ? 'مفيش عروض متاحة لطريقة الاستلام دي.'
      : 'There are no offers for this order method.';
  String get storeRequired => ar
      ? 'افتح السلة من صفحة المطعم عشان تشوف عروضه.'
      : 'Open the cart from the restaurant menu to see its offers.';
  String saving(String amount) => ar ? 'توفير تقديري $amount' : 'Save about $amount';
  String get unavailable =>
      ar ? 'العرض غير متاح. حدّث العروض واختر من جديد.' :
          'This offer is unavailable. Refresh the offers and choose again.';
  String get loadFailed =>
      ar ? 'تعذر تحميل العروض' : 'Could not load offers';
  String get freeDelivery => ar ? 'توصيل مجاني' : 'Free delivery';
  String percent(String value) => ar ? '$value٪' : '$value%';
  String daysLeft(String value) => ar ? 'الأيام المتبقية: $value' : 'Days left: $value';
  String usesLeft(String value) => ar ? 'الاستخدامات المتبقية: $value' : 'Uses left: $value';
  String get confirmedDiscount => ar ? 'الخصم' : 'Discount';
  String get tax => ar ? 'الضريبة' : 'Tax';
  String get estimatedDiscount => ar ? 'الخصم التقديري' : 'Estimated discount';
  String get finalAtConfirmation =>
      ar ? 'الإجمالي النهائي يظهر في تأكيد الطلب حسب حساب المطعم.' :
          'The restaurant’s final total appears on the order confirmation.';
  String get dineInPricing =>
      ar ? 'الإجمالي قبل رسوم خدمة الترابيزة إن وجدت' :
          'Total before any dine-in service charge';
}
