import 'dart:ui';

class OfferTranslations {
  const OfferTranslations(this.locale);
  final Locale locale;
  bool get ar => locale.languageCode == 'ar';

  String get title => ar ? 'عروض وخصومات' : 'Offers and discounts';
  String get noOffer => ar ? 'بدون عرض' : 'No offer';
  String get choose => ar ? 'اختر عرضًا' : 'Choose an offer';
  String get unavailable =>
      ar ? 'العرض غير متاح. حدّث العروض واختر من جديد.' :
          'This offer is unavailable. Refresh the offers and choose again.';
  String get loadFailed =>
      ar ? 'تعذر تحميل العروض' : 'Could not load offers';
  String get freeDelivery => ar ? 'توصيل مجاني' : 'Free delivery';
  String discount(String percent) => ar ? 'خصم $percent٪' : '$percent% off';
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
