import 'package:equatable/equatable.dart';

import 'insta_pay_payment.dart';
import 'payment_method.dart';

class CustomerOrder extends Equatable {
  const CustomerOrder({
    required this.id, this.userId, this.storeId, this.storeNameAr,
    this.storeNameEn, this.orderType, this.status, this.addressId,
    this.tableId, this.tableName, this.subTotal, this.deliveryFee,
    this.totalAmount, this.offerId, this.discountAmount, this.taxAmount,
    this.commissionRate, this.commissionAmount,
    this.isCommissionCollected, this.notes, this.createdDateTime,
    this.driver, this.tableCapacity, this.paymentMethod,
    this.instaPayNumber, this.instaPayName, this.instaPayPaymentLink,
    required this.items,
  });
  final String id;
  final String? userId, storeId, storeNameAr, storeNameEn, addressId, tableId,
      tableName, notes, offerId;
  final int? orderType, status;
  final num? subTotal, deliveryFee, totalAmount, commissionRate, commissionAmount;
  final num? discountAmount, taxAmount;
  final bool? isCommissionCollected;
  final DateTime? createdDateTime;
  final List<OrderLine> items;
  final OrderDriver? driver;
  final int? tableCapacity;
  final PaymentMethod? paymentMethod;
  final String? instaPayNumber, instaPayName, instaPayPaymentLink;

  /// Parsed InstaPay destination/amount from backend order fields.
  /// Null when the order does not carry usable InstaPay details.
  InstaPayPayment? get instaPayPayment => InstaPayPayment.fromOrder(
        storeId: storeId,
        instaPayNumber: instaPayNumber,
        instaPayName: instaPayName,
        instaPayPaymentLink: instaPayPaymentLink,
        totalAmount: totalAmount,
      );

  /// InstaPay details only when the backend selected InstaPay for this order.
  /// Historical cash orders may still carry InstaPay fields; those are ignored.
  InstaPayPayment? get validInstaPayPayment =>
      paymentMethod == PaymentMethod.instaPay &&
              userId?.isNotEmpty == true &&
              instaPayPayment?.matchesOrder(storeId, totalAmount) == true
          ? instaPayPayment
          : null;

  @override
  List<Object?> get props => [
    id, userId, storeId, storeNameAr, storeNameEn, orderType, status, addressId,
    tableId, tableName, subTotal, deliveryFee, totalAmount, commissionRate,
    commissionAmount, isCommissionCollected, notes, createdDateTime, driver,
    tableCapacity, offerId, discountAmount, taxAmount, paymentMethod,
    instaPayNumber, instaPayName, instaPayPaymentLink, items,
  ];
}

class OrderLine extends Equatable {
  const OrderLine({
    this.imageUrl, this.id, this.menuItemId, this.nameAr, this.nameEn, this.menuItemOptionId,
    this.optionNameAr, this.optionNameEn, this.optionPrice, this.unitPrice,
    this.quantity, this.lineTotal, required this.addons,
  });
  final String? id, menuItemId, nameAr, nameEn, menuItemOptionId,
      optionNameAr, optionNameEn;
  final num? optionPrice, unitPrice, lineTotal;
  final int? quantity;
  final String? imageUrl;
  final List<OrderAddon> addons;

  @override
  List<Object?> get props => [id, menuItemId, nameAr, nameEn, menuItemOptionId,
    optionNameAr, optionNameEn, optionPrice, unitPrice, quantity, lineTotal,
    imageUrl, addons];
}

class OrderAddon extends Equatable {
  const OrderAddon({this.id, this.nameAr, this.nameEn, this.price});
  final String? id, nameAr, nameEn;
  final num? price;

  @override
  List<Object?> get props => [id, nameAr, nameEn, price];
}

class RestaurantTable {
  const RestaurantTable({required this.id, required this.storeId, this.name, this.capacity});
  final String id, storeId;
  final String? name;
  final int? capacity;
}

class OrdersPage {
  const OrdersPage(this.items, this.pageNumber, this.hasNextPage);
  final List<CustomerOrder> items;
  final int pageNumber;
  final bool hasNextPage;
}

class OrderDriver extends Equatable {
  const OrderDriver({this.name, this.phone, this.plate});
  final String? name, phone, plate;

  @override
  List<Object?> get props => [name, phone, plate];
}
