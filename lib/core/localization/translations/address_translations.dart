import 'package:flutter/widgets.dart';

class AddressTranslations {
  AddressTranslations(this.locale);

  final Locale locale;

  bool get _isArabic => locale.languageCode == 'ar';

  String get deleteAddress => _isArabic ? 'حذف العنوان' : 'Delete address';
  String get deleteAddressPrompt => _isArabic ? 'تحب تحذف العنوان ده من عناوينك؟' : 'Remove this saved address?';
  String get addressDeleted => _isArabic ? 'تم حذف العنوان' : 'Address deleted';
  String get addressDeleteFailed => _isArabic ? 'تعذّر حذف العنوان. جرّب مرة تانية.' : 'Could not delete the address. Try again.';

  String get setupTitle =>
      _isArabic ? 'إعداد عنوان التوصيل' : 'Set up your delivery address';

  String get setupSubtitle => _isArabic
      ? 'أضف عنوانك الأول للمتابعة إلى الصفحة الرئيسية'
      : 'Add your first address to continue to Home';

  String get emptyTitle =>
      _isArabic ? 'لا يوجد عنوان محفوظ' : 'No saved addresses';

  String get emptyMessage => _isArabic
      ? 'أضف عنوانك حتى نتمكن من توصيل طلباتك بدقة'
      : 'Add your address so we can deliver your orders accurately';

  String get addAddress => _isArabic ? 'إضافة عنوان' : 'Add address';

  String get addAddressHint => _isArabic
      ? 'سيتم فتح خريطة اختيار الموقع في الخطوة التالية'
      : 'Map picker will open in the next step';

  String get myAddressesTitle => _isArabic ? 'عناويني' : 'My addresses';

  // ---- Home address management --------------------------------------------

  /// Sheet title opened from the Home address row.
  String get managerTitle =>
      _isArabic ? 'عنوان التوصيل' : 'Delivery address';

  String get managerSubtitle => _isArabic
      ? 'اختر عنوانًا للتوصيل أو أضف عنوانًا جديدًا'
      : 'Choose where your order goes, or add a new address';

  String get selectAction => _isArabic ? 'توصيل هنا' : 'Deliver here';

  String get editAction => _isArabic ? 'تعديل' : 'Edit';

  String get editTitle => _isArabic ? 'تعديل العنوان' : 'Edit address';

  String get editSubtitle => _isArabic
      ? 'حدّث بيانات العنوان أو موقعه على الخريطة'
      : 'Update the details or the position on the map';

  String get changeLocationOnMap =>
      _isArabic ? 'تغيير الموقع على الخريطة' : 'Change location on map';

  String get saveChanges => _isArabic ? 'حفظ التعديلات' : 'Save changes';

  String get updatedSuccess =>
      _isArabic ? 'تم تحديث العنوان بنجاح' : 'Address updated successfully';

  String get selectedBadge => _isArabic ? 'قيد الاستخدام' : 'In use';

  String get loading => _isArabic ? 'جارٍ التحميل' : 'Loading';

  String get loadFailed =>
      _isArabic ? 'تعذر تحميل العناوين' : "We couldn't load your addresses";

  String get retry => _isArabic ? 'حاول مرة أخرى' : 'Try again';

  String get addressListSemanticLabel =>
      _isArabic ? 'قائمة العناوين' : 'Address list';

  String get defaultBadge => _isArabic ? 'افتراضي' : 'Default';

  String get homeLabel => _isArabic ? 'المنزل' : 'Home';
  String get workLabel => _isArabic ? 'العمل' : 'Work';
  String get otherLabel => _isArabic ? 'أخرى' : 'Other';

  String labelFor(String label) {
    switch (label.toLowerCase()) {
      case 'home':
        return homeLabel;
      case 'work':
        return workLabel;
      default:
        return otherLabel;
    }
  }

  String get comingSoonTitle =>
      _isArabic ? 'خريطة اختيار الموقع قادم قريبًا' : 'Map picker coming soon';

  String get comingSoonMessage => _isArabic
      ? 'سيتم ربط هذه الخطوة بخريطة اختيار الموقع في المرحلة القادمة'
      : 'This will connect to the map location picker in the next step';

  String get comingSoonAction => _isArabic ? 'حسنًا' : 'Got it';

  // --- Map Location Picker (Step 3) ---
  String get mapPickerTitle => _isArabic ? 'اختر الموقع' : 'Select location';
  String get mapPickerInstructions => _isArabic
      ? 'اضغط على المكان المطلوب أو حرّك الخريطة لحد ما الدبوس يشير إليه'
      : 'Tap a place or move the map until the pin points to it';

  String get mapPickerFallbackNotice => _isArabic
      ? 'موقع تقريبي (سوهاج) — حرك الخريطة أو اضغط إعادة التمركز'
      : 'Approximate location (Sohag) — move map or tap recenter';

  String get mapPickerRecenter => _isArabic ? 'موقعي الحالي' : 'My current location';
  String get mapPickerIsManualLabel =>
      _isArabic ? 'موقع محدد على الخريطة' : 'Location selected on the map';
  String get mapPickerRecenterSemanticLabel => _isArabic
      ? 'إعادة التمركز إلى موقعي الحالي'
      : 'Recenter to my current location';

  String get mapPickerConfirm =>
      _isArabic ? 'تأكيد الموقع' : 'Confirm location';
  String get mapPickerConfirmSemanticLabel =>
      _isArabic ? 'تأكيد الموقع المحدد' : 'Confirm selected location';

  String get mapPickerLocating =>
      _isArabic ? 'جارٍ تحديد الموقع…' : 'Locating…';

  String get mapPickerAttribution => '© OpenFreeMap';

  String get mapPickerErrorServiceDisabled =>
      _isArabic ? 'خدمات الموقع معطلة' : 'Location services are disabled';

  String get mapPickerErrorPermissionDenied =>
      _isArabic ? 'تم رفض إذن الموقع' : 'Location permission denied';

  String get mapPickerErrorPermanentlyDenied => _isArabic
      ? 'تم رفض إذن الموقع نهائيًا — فعّله من الإعدادات'
      : 'Location permission permanently denied — enable in settings';

  String get mapPickerErrorRetrievalFailed => _isArabic
      ? 'تعذر الحصول على موقعك الحالي'
      : 'Could not get current location';

  String mapPickerCoordinatesLabel(double lat, double lng) => _isArabic
      ? 'الإحداثيات: ${lat.toStringAsFixed(5)}، ${lng.toStringAsFixed(5)}'
      : 'Coordinates: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';

  String get mapPickerIsApproximateLabel =>
      _isArabic ? 'موقع تقريبي' : 'Approximate location';

  String get mapPickerIsDeviceLabel =>
      _isArabic ? 'موقع جهازك' : 'Your device location';

  // --- Map configuration error (Phase E.1) ---
  // Shown when release build has no GEOAPIFY_API_KEY. Never falls back to OSM.
  String get mapPickerConfigErrorTitle =>
      _isArabic ? 'تعذر تحميل الخريطة' : 'Map unavailable';

  String get mapPickerConfigErrorBody => _isArabic
      ? 'إعداد الخريطة غير مكتمل. يرجى التواصل مع الدعم أو المحاولة لاحقًا.'
      : 'Map configuration is incomplete. Please contact support or try again later.';

  // --- Tile loading error (Phase E.1) ---
  // Single debounced banner; does not claim HTTP status distinction.
  String get mapPickerTileError => _isArabic
      ? 'تعذر تحميل بعض أجزاء الخريطة. يمكنك تحريك الخريطة أو إعادة المحاولة.'
      : 'Some map tiles failed to load. You can still move the map.';

  // --- Address Details (Phase C) ---
  String get detailsTitle => _isArabic ? 'تفاصيل العنوان' : 'Address details';
  String get detailsSubtitle => _isArabic
      ? 'أضف تفاصيل العنوان لموقعك المحدد على الخريطة'
      : 'Add details for your selected location';

  String get detailsLocationSectionTitle =>
      _isArabic ? 'الموقع المحدد' : 'Selected location';
  String detailsLocationCoordinates(double lat, double lng) => _isArabic
      ? 'الإحداثيات: ${lat.toStringAsFixed(5)}، ${lng.toStringAsFixed(5)}'
      : 'Coordinates: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
  String get detailsLocationHint => _isArabic
      ? 'سيتم حفظ هذه الإحداثيات مع عنوانك'
      : 'These coordinates will be saved with your address';

  String get detailsLabelSectionTitle =>
      _isArabic ? 'تصنيف العنوان' : 'Address label';
  String get detailsLabelHint =>
      _isArabic ? 'اختر تصنيفًا لعنوانك' : 'Choose a label for your address';

  String get detailsFieldTitleLabel => _isArabic ? 'عنوان مختصر' : 'Title';
  String get detailsFieldTitleHint =>
      _isArabic ? 'مثال: منزل، مكتب' : 'e.g. Home, Office';
  String get detailsFieldDistrictLabel => _isArabic ? 'الحي' : 'District';
  String get detailsFieldDistrictHint =>
      _isArabic ? 'اسم الحي أو المنطقة' : 'District or area';
  String get detailsFieldCityLabel => _isArabic ? 'المدينة' : 'City';
  String get detailsFieldCityHint => _isArabic ? 'مثال: سوهاج' : 'e.g. Sohag';
  String get detailsFieldDetailsLabel =>
      _isArabic ? 'تفاصيل إضافية' : 'Details';
  String get detailsFieldDetailsHint => _isArabic
      ? 'رقم المبنى، الشارع، علامة مميزة'
      : 'Building no., street, landmark';

  String get detailsSubmit => _isArabic ? 'حفظ العنوان' : 'Save address';
  String get detailsSubmitting => _isArabic ? 'جارٍ الحفظ…' : 'Saving…';
  String get detailsSuccess =>
      _isArabic ? 'تم حفظ العنوان بنجاح' : 'Address saved successfully';
  String get detailsErrorTitle =>
      _isArabic ? 'تعذر حفظ العنوان' : 'Could not save address';
  String get detailsErrorRetry => _isArabic ? 'إعادة المحاولة' : 'Retry';
  String get detailsValidationMessage => _isArabic
      ? 'يرجى تصحيح الحقول المشار إليها'
      : 'Please correct the highlighted fields';
  String get detailsRequiredField =>
      _isArabic ? 'هذا الحقل مطلوب' : 'This field is required';

  String get navigationFailed => _isArabic
      ? 'تعذر فتح الخريطة، حاول مرة أخرى'
      : 'Could not open the map. Please try again.';
}
