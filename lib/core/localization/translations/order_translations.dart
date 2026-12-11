import 'package:flutter/widgets.dart';

import '../../../features/orders/domain/order_repository.dart';
import '../../error/failures.dart';
import 'catalog_translations.dart';

class OrderTranslations {
  const OrderTranslations(this.locale);
  final Locale locale;
  bool get ar => locale.languageCode == 'ar';
  String get myOrders => ar ? 'طلباتي' : 'My orders';
  String get receipt => ar ? 'تفاصيل الطلب' : 'Order details';
  String get success => ar ? 'تم تأكيد طلبك' : 'Order confirmed';
  String get submit => ar ? 'تأكيد وإرسال الطلب' : 'Place order';
  String get confirmSendTitle => ar ? 'إرسال الطلب؟' : 'Send this order?';
  String get confirmSendMessage => ar
      ? 'هيتم إرسال طلبك للمطعم. بعد الإرسال، مش هتقدر تتراجع من صفحة إتمام الطلب.'
      : 'Your order will be sent to the restaurant. Once sent, you cannot undo it from checkout.';
  String get reviewedOrderChanged => ar
      ? 'تفاصيل الطلب اتغيّرت. راجعها قبل ما تأكّد الإرسال.'
      : 'The order details changed. Review them before confirming.';
  String get cash => ar ? 'الدفع نقدًا' : 'Pay in cash';
  String get paymentMethod => ar ? 'طريقة الدفع' : 'Payment method';
  String get cashOnDelivery =>
      ar ? 'نقدًا عند الاستلام' : 'Cash on delivery';
  String get unknownPaymentMethod =>
      ar ? 'طريقة دفع غير معروفة' : 'Unknown payment method';
  String get fulfillmentUnavailable => ar
      ? 'طريقة الطلب دي مش متاحة دلوقتي للمحل.'
      : 'This order method is not currently offered by the store.';
  String get noFulfillment => ar
      ? 'المحل لا يستقبل طلبات بأي طريقة حاليًا.'
      : 'This store is not accepting orders by any method right now.';
  String get instaPay => ar ? 'إنستاباي' : 'InstaPay';
  String get instaPayNotOffered => ar
      ? 'غير متاح في هذا المطعم'
      : 'Not available at this restaurant';
  String get instaPayUnavailable => ar
      ? 'بيانات إنستاباي للمحل اتغيّرت. راجع طريقة الدفع قبل التأكيد.'
      : 'The store’s InstaPay details changed. Review the payment method before confirming.';
  String get instaPayConfirmTitle =>
      ar ? 'إرسال الطلب والدفع بإنستاباي؟' : 'Place order and pay with InstaPay?';
  String instaPayConfirmMessage({required bool opensLink}) => opensLink
      ? ar
          ? 'هنسجّل الطلب في انتظار الدفع، وننسخ المبلغ النهائي، ونفتح رابط إنستاباي. اتأكد من المستلم قبل التحويل. المطعم هيأكد الطلب بعد التحقق من الدفع.'
          : 'We’ll place the order pending payment, copy the final amount and open InstaPay. Check the recipient before transferring. The restaurant will confirm the order after verifying payment.'
      : ar
          ? 'هنسجّل الطلب في انتظار الدفع ونعرض المبلغ النهائي وبيانات التحويل. المطعم هيأكد الطلب بعد التحقق من الدفع.'
          : 'We’ll place the order pending payment and show the final amount and transfer details. The restaurant will confirm the order after verifying payment.';
  String get instaPayContinue =>
      ar ? 'متابعة للدفع' : 'Continue to payment';
  String get instaPayOrderPlaced => ar
      ? 'تم تسجيل طلبك في انتظار الدفع.'
      : 'Order placed. Payment is pending.';
  String get instaPayUnconfirmed => ar
      ? 'السيرفر ما أكدش بيانات دفع إنستاباي. ما تحولش أي مبلغ وراجع طلباتك قبل إعادة الطلب.'
      : 'The server did not confirm InstaPay details. Do not transfer money; check your orders before trying again.';
  String instaPayRecipient(String recipient) =>
      ar ? 'حساب المستلم: $recipient' : 'Recipient account: $recipient';
  String instaPayRecipientName(String name) =>
      ar ? 'اسم المستلم: $name' : 'Recipient name: $name';
  String instaPayAmount(String amount) =>
      ar ? 'المبلغ المطلوب: $amount ج.م' : 'Exact amount: EGP $amount';
  String get instaPayPending => ar
      ? 'الدفع في انتظار تحقق المطعم. لو حوّلت المبلغ، ما تدفعش مرة تانية.'
      : 'Awaiting restaurant verification. If you already transferred the money, do not pay again.';
  String get instaPayVerified =>
      ar ? 'المطعم أكد استلام التحويل.' : 'The restaurant verified the transfer.';
  String get instaPayRejected => ar
      ? 'المطعم لم يقبل التحويل. تواصل مع المطعم قبل الدفع مرة أخرى.'
      : 'The restaurant did not accept the transfer. Contact the restaurant before paying again.';
  String get instaPayCopyAmount => ar ? 'نسخ المبلغ' : 'Copy amount';
  String get instaPayCopied => ar ? 'تم نسخ المبلغ' : 'Amount copied';
  String get instaPayCopyFailed => ar ? 'تعذر نسخ المبلغ' : 'Could not copy the amount';
  String get instaPayCopyRecipient => ar ? 'نسخ حساب المستلم' : 'Copy recipient';
  String get instaPayRecipientCopied => ar ? 'تم نسخ حساب المستلم' : 'Recipient copied';
  String get instaPayRecipientCopyFailed =>
      ar ? 'تعذر نسخ حساب المستلم' : 'Could not copy the recipient';
  String get instaPayManualTransfer => ar
      ? 'افتح إنستاباي وانسخ بيانات التحويل. اتأكد من اسم المستلم جوّه إنستاباي قبل ما تدفع.'
      : 'Open InstaPay and use these transfer details. Verify the recipient in InstaPay before paying.';
  String get instaPayVerifyTitle =>
      ar ? 'أكّد بياناتك أولاً' : 'Confirm your details first';
  String get instaPayVerifyBody => ar
      ? 'الدفع بإنستاباي يتطلب تأكيد الإيميل ورقم الموبايل.'
      : 'Paying with InstaPay requires a confirmed email and phone number.';
  String get phoneVerifyBody => ar
      ? 'لازم تأكّد رقم الموبايل قبل ما تطلب.'
      : 'Confirm your phone number before placing an order.';
  String get instaPayEmailNotConfirmed =>
      ar ? 'الإيميل غير مؤكد' : 'Email is not confirmed';
  String get instaPayPhoneNotConfirmed =>
      ar ? 'رقم الموبايل غير مؤكد' : 'Phone number is not confirmed';
  String get instaPayVerifyAction => ar ? 'فتح الحساب' : 'Open profile';
  String get instaPayVerifyClose => ar ? 'إغلاق' : 'Close';
  String get instaPayVerifyFailed => ar
      ? 'تعذر التحقق من حسابك. حاول مرة أخرى.'
      : 'Could not verify your account. Try again.';
  String get instaPayOpen => ar ? 'فتح إنستاباي' : 'Open InstaPay';
  String get instaPayOpenFailed => ar
      ? 'تعذر فتح رابط إنستاباي. تأكد إن التطبيق مثبت أو إن المتصفح متاح.'
      : 'Could not open the InstaPay link. Check that InstaPay or a browser is available.';
  String get chooseTable => ar ? 'اختار طاولتك' : 'Choose your table';
  String get method => ar ? 'طريقة استلام الطلب' : 'Order method';
  String get newOrder => ar ? 'طلب جديد' : 'New order';
  String get all => ar ? 'كل الحالات' : 'All statuses';
  String get empty =>
      ar ? 'لا توجد طلبات بهذه الحالة' : 'No orders match this view';
  String get more => ar ? 'عرض المزيد' : 'Load more';
  String get pendingMethods => ar
      ? 'طريقة الطلب دي غير متاحة حاليًا'
      : 'This order method is currently unavailable';
  String get verifyHistory => ar
      ? 'تعذّر تأكيد نتيجة الإرسال. راجع طلباتك قبل إرسال طلب آخر.'
      : 'We could not confirm submission. Check your orders before placing another order.';
  String get reviewCart => ar
      ? 'راجع الأصناف والكميات والأسعار الحالية في السلة.'
      : 'Review the current items, quantities and prices in your cart.';
  String get noTables => ar
      ? 'لا توجد طاولات منشورة لهذا المطعم.'
      : 'This restaurant has no listed tables.';
  String get unknownStore => ar
      ? 'افتح السلة من قائمة المطعم الذي طلبت منه لعرض طاولاته. يجب أن تنتمي كل الأصناف لنفس المطعم.'
      : 'Open the cart from the restaurant menu to see its tables. All cart items must belong to that restaurant.';
  String seats(int capacity) =>
      ar ? '${count(capacity)} مقاعد' : '${count(capacity)} seats';
  String get requestedAddress =>
      ar ? 'عنوان التوصيل الذي اخترته' : 'Requested delivery address';
  String get unconfirmedAddress => ar
      ? 'لم يؤكد الخادم عنوان التوصيل في الإيصال.'
      : 'The server did not confirm this delivery address on the receipt.';
  String get table => ar ? 'الطاولة' : 'Table';
  String get address => ar ? 'عنوان التوصيل' : 'Delivery address';
  String get unknown => ar ? 'غير محدد' : 'Not provided';
  String id(String id) => ar ? 'رقم الطلب $id' : 'Order $id';
  String count(int? n) =>
      n == null ? unknown : CatalogTranslations(locale).number(n);
  String statusLabel(int? status) => switch (status) {
        0 => newOrder,
        1 => ar ? 'تم التأكيد' : 'Confirmed',
        2 => ar ? 'جارٍ التحضير' : 'Preparing',
        3 => ar ? 'تم التحضير' : 'Ready',
        4 => ar ? 'في الطريق' : 'On the way',
        5 => ar ? 'تم التسليم' : 'Delivered',
        6 => ar ? 'ملغي' : 'Cancelled',
        null => unknown,
        _ => ar ? 'الحالة ${count(status)}' : 'Status ${count(status)}',
      };
  String methodName(CheckoutMethod method) => switch (method) {
        CheckoutMethod.delivery => ar ? 'توصيل' : 'Delivery',
        CheckoutMethod.pickup => ar ? 'استلام من المطعم' : 'Pickup',
        CheckoutMethod.dineIn => ar ? 'تناول في المطعم' : 'Dine-in',
      };
  String methodCode(int? code) {
    if (code == 0) return methodName(CheckoutMethod.pickup);
    if (code == 1) return methodName(CheckoutMethod.dineIn);
    if (code == 2) return methodName(CheckoutMethod.delivery);
    return code == null
        ? unknown
        : (ar ? 'نوع الطلب ${count(code)}' : 'Order type ${count(code)}');
  }

  String get storeClosed =>
      ar ? 'المطعم مغلق حاليًا.' : 'This restaurant is currently closed.';
  String get storeAvailabilityUnknown => ar
      ? 'تعذّر التحقق من إتاحة المطعم. حاول مرة أخرى.'
      : 'Could not verify restaurant availability. Try again.';

  String failure(Failure failure) {
    if (failure.backendCode == 'store_closed') return storeClosed;
    if (failure.backendCode == 'no_fulfillment') return noFulfillment;
    if (failure.backendCode == 'store_availability_unknown') {
      return storeAvailabilityUnknown;
    }
    if (failure.backendCode == 'review_cart') return reviewCart;
    if (failure.backendCode == 'unknown_store') return unknownStore;
    if (failure.backendCode == 'rate_limited') {
      return ar
          ? 'الطلبات كثيرة الآن. انتظر قليلاً ثم حاول مرة أخرى.'
          : 'Too many requests. Wait a moment, then try again.';
    }
    if (failure.backendCode == 'invalid_table') {
      return ar
          ? 'الطاولة لم تعد متاحة لهذا المطعم. حدّث قائمة الطاولات.'
          : 'This table is no longer listed for this restaurant. Refresh the tables.';
    }
    if (failure.code == FailureCode.invalidCredentials) {
      return ar
          ? 'انتهت الجلسة أو لا تملك صلاحية الوصول. سجّل الدخول مجددًا.'
          : 'Access denied. Sign in again.';
    }
    if (failure.code == FailureCode.validation) {
      return failure.debugMessage ??
          (ar
              ? 'رفض الخادم الطلب. راجع تفاصيله.'
              : 'Order rejected. Review its details.');
    }
    return ar
        ? 'تعذّر تحميل البيانات. حاول مرة أخرى.'
        : 'Could not load the data. Try again.';
  }
}
