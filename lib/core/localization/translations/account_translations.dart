import 'package:flutter/widgets.dart';

/// Copy of the Account tab: the profile itself, its editing, and preferences.
class AccountTranslations {
  AccountTranslations(this.locale);

  final Locale locale;

  bool get _isArabic => locale.languageCode == 'ar';

  String get title => _isArabic ? 'حسابي' : 'My account';
  String get profileSubtitle => _isArabic
      ? 'إدارة حسابك ومظهر التطبيق من مكان واحد.'
      : 'Manage your account and appearance from one place.';
  String get overview => _isArabic ? 'نظرة على الحساب' : 'Account overview';
  String get deleteAccount => _isArabic ? 'حذف الحساب' : 'Delete account';
  String get deleteAccountMessage => _isArabic
      ? 'سيُحذف حساب لقمة المرتبط بهذا البريد نهائيًا، وسيتم تسجيل خروجك. لا يمكنك التراجع عن الحذف.'
      : 'This permanently deletes the Luqma account linked to this email and signs you out. It cannot be undone.';
  String get deleteAccountPhrase => _isArabic ? 'مسح الحساب' : 'DELETE ACCOUNT';
  String get deleteAccountInstruction => _isArabic
      ? 'اكتب العبارة التالية لتأكيد الحذف:'
      : 'Type the following phrase to confirm deletion:';
  String get deleteAccountConfirmation =>
      _isArabic ? 'عبارة التأكيد' : 'Confirmation phrase';
  String get deleteAccountFailed => _isArabic
      ? 'تعذّر تأكيد حذف الحساب.'
      : 'Could not confirm account deletion.';
  String get accountSection => _isArabic ? 'الحساب' : 'Account';

  // ------------------------------------------------------------
  // Profile fields
  // ------------------------------------------------------------
  String get email => _isArabic ? 'البريد الإلكتروني' : 'Email';
  String get emailLabel => _isArabic ? 'البريد الإلكتروني' : 'Email';
  String get name => _isArabic ? 'الاسم' : 'Name';
  String get nameLabel => _isArabic ? 'الاسم' : 'Name';
  String get phone => _isArabic ? 'الهاتف' : 'Phone';
  String get address => _isArabic ? 'العنوان' : 'Address';
  String get deliveryAddress =>
      _isArabic ? 'عنوان التوصيل' : 'Delivery address';
  String get memberSince => _isArabic ? 'عضو منذ' : 'Member since';

  String get unavailable =>
      _isArabic ? 'غير متاح حاليًا' : 'Currently unavailable';
  String get emailVerified => _isArabic ? 'البريد موثّق' : 'Email verified';
  String get emailNotVerified =>
      _isArabic ? 'البريد غير موثّق' : 'Email not verified';
  String get verified => _isArabic ? 'مؤكد' : 'Verified';
  String get notVerified => _isArabic ? 'غير مؤكد' : 'Not verified';

  // ------------------------------------------------------------
  // Actions
  // ------------------------------------------------------------
  String get editProfile => _isArabic ? 'تعديل الملف الشخصي' : 'Edit profile';
  String get editProfileSubtitle => _isArabic
      ? 'عدّل اسمك ورقم هاتفك وعنوانك'
      : 'Update your name, phone and address';
  String get changePassword =>
      _isArabic ? 'تغيير كلمة المرور' : 'Change password';
  String get changePasswordSubtitle => _isArabic
      ? 'أرسلنا رمز تحقق إلى بريدك المسجّل'
      : 'We send a code to your registered email';

  String get save => _isArabic ? 'حفظ' : 'Save';
  String get saving => _isArabic ? 'جارٍ الحفظ' : 'Saving';
  String get retry => _isArabic ? 'إعادة المحاولة' : 'Retry';

  // ------------------------------------------------------------
  // Profile loading and saving
  // ------------------------------------------------------------
  String get profileLoading =>
      _isArabic ? 'جارٍ تحميل ملفك الشخصي' : 'Loading your profile';
  String get profileLoadFailed => _isArabic
      ? 'تعذر تحميل ملفك الشخصي. تحقق من اتصالك وحاول مرة أخرى.'
      : 'Your profile could not be loaded. Check your connection and try again.';
  String get profileSaveFailed => _isArabic
      ? 'تعذر حفظ التغييرات. حاول مرة أخرى.'
      : 'Your changes could not be saved. Please try again.';
  String get profileUpdated => _isArabic
      ? 'تم تحديث الملف الشخصي بنجاح'
      : 'Your profile has been updated';

  /// Shown under the email field, before the user does anything: the API is
  /// verified to ignore this field, so the form must not imply it is editable.
  String get emailChangeHint => _isArabic
      ? 'لا يمكن تغيير البريد الإلكتروني من التطبيق حاليًا.'
      : 'Your email address cannot be changed from the app at the moment.';

  /// Shown when the update succeeded but the backend stored a different email
  /// address than the one submitted. The API is verified to ignore that field,
  /// so this is deliberately explicit instead of reporting a silent success.
  String get emailChangeNotApplied => _isArabic
      ? 'لم يتم تغيير البريد الإلكتروني. لا يمكن تعديله من التطبيق حاليًا.'
      : 'Your email address was not changed. It cannot be edited from the app '
          'at the moment.';

  // ------------------------------------------------------------
  // In-app password reset
  // ------------------------------------------------------------
  String get changePasswordTitle =>
      _isArabic ? 'تغيير كلمة المرور' : 'Change your password';
  String get changePasswordIntro => _isArabic
      ? 'أدخل الرمز الذي أرسلناه إلى بريدك وكلمة مرور جديدة.'
      : 'Enter the code we sent to your email and choose a new password.';
  String get resetCodeSentTo =>
      _isArabic ? 'أرسلنا رمز التحقق إلى' : 'We sent a verification code to';
  String get resetCodeDelivered => _isArabic ? 'تم إرسال الرمز' : 'Code sent';
  String get sendingResetCode =>
      _isArabic ? 'جارٍ إرسال الرمز' : 'Sending the code';
  String get resetCodeSendFailed => _isArabic
      ? 'تعذر إرسال رمز التحقق. حاول مرة أخرى.'
      : 'The verification code could not be sent. Please try again.';
  String get resendResetCode => _isArabic ? 'إعادة إرسال الرمز' : 'Resend code';
  String get resetPasswordAction =>
      _isArabic ? 'تغيير كلمة المرور' : 'Change password';
  String get resetPasswordSuccess => _isArabic
      ? 'تم تغيير كلمة المرور بنجاح'
      : 'Your password has been changed';
  String get resetPasswordFailed => _isArabic
      ? 'تعذر تغيير كلمة المرور. تحقق من الرمز وحاول مرة أخرى.'
      : 'Your password could not be changed. Check the code and try again.';

  /// Shown when the profile carries no email address, so no code can be sent.
  String get profileEmailMissing => _isArabic
      ? 'لا يوجد بريد إلكتروني مرتبط بحسابك، لذلك لا يمكن إرسال رمز التحقق.'
      : 'Your account has no email address on file, so a verification code '
          'cannot be sent.';
  String get profileEmailMissingHelp => _isArabic
      ? 'يمكنك استعادة كلمة المرور من شاشة تسجيل الدخول بإدخال بريدك يدويًا.'
      : 'You can still recover your password from the sign-in screen by '
          'entering your email manually.';
  String get useSignInRecovery => _isArabic
      ? 'الاستعادة من شاشة تسخول الدخول'
      : 'Recover from the sign-in screen';

  String get appearance =>
      _isArabic ? 'المظهر واللغة' : 'Appearance & language';
  String get preferences => _isArabic ? 'التفضيلات' : 'Preferences';
  String get languageSubtitle => _isArabic
      ? 'بدّل بين العربية والإنجليزية'
      : 'Switch between Arabic and English';

  String get logout => _isArabic ? 'تسجيل الخروج' : 'Log out';
  String get logoutConfirmTitle => _isArabic ? 'تسجيل الخروج؟' : 'Log out?';
  String get logoutConfirmMessage => _isArabic
      ? 'ستحتاج إلى تسجيل الدخول مرة أخرى من أجل المتابعة.'
      : 'You will need to sign in again to continue.';
}
