import 'package:flutter/foundation.dart' show kDebugMode;

import '../../../core/error/failures.dart';
import '../../../core/payments/insta_pay_destination.dart';
import '../../cart/domain/entities/cart.dart';
import '../../catalog/domain/entities/store.dart';
import '../../catalog/domain/queries/catalog_identifiers.dart';
import '../../catalog/domain/queries/catalog_paging.dart';
import '../../catalog/domain/queries/menu_item_query.dart';
import '../../catalog/domain/usecases/get_menu_items_use_case.dart';
import '../../catalog/domain/usecases/ensure_store_open_use_case.dart';
import 'customer_order.dart';
import 'insta_pay_payment.dart';

/// Debug runs use the verified test mapping. Release builds require explicit codes.
enum CheckoutMethod {
  delivery(int.fromEnvironment('LUQMA_ORDER_TYPE_DELIVERY',
      defaultValue: kDebugMode ? 2 : -1)),
  pickup(int.fromEnvironment('LUQMA_ORDER_TYPE_PICKUP',
      defaultValue: kDebugMode ? 0 : -1)),
  dineIn(int.fromEnvironment('LUQMA_ORDER_TYPE_DINE_IN',
      defaultValue: kDebugMode ? 1 : -1));

  const CheckoutMethod(this.code);
  final int code;

  bool get isConfirmed =>
      code >= 0 &&
      code <= 2 &&
      values.where((method) => method.code == code).length == 1;

  bool isAvailableFor(Store? store) =>
      isConfirmed &&
      (switch (this) {
        CheckoutMethod.delivery => store?.isDelivery != false,
        CheckoutMethod.pickup => store?.isPickup != false,
        CheckoutMethod.dineIn => store?.isDineIn != false,
      });
}

abstract interface class OrderRepository {
  Future<CustomerOrder> checkout({
    required CheckoutMethod method,
    String? addressId,
    String? tableId,
    String? offerId,
    String? notes,
    bool payWithInstaPay = false,
  });
  Future<void> rateStore(String storeId, int rating, String comment);
  Future<OrdersPage> myOrders({required int pageNumber, int? status});
  Future<List<RestaurantTable>> tables(String storeId);
}

class PlaceOrderUseCase {
  const PlaceOrderUseCase(this._orders, {EnsureStoreOpenUseCase? ensureOpen})
      : _ensureOpen = ensureOpen;
  final OrderRepository _orders;
  final EnsureStoreOpenUseCase? _ensureOpen;

  Future<Store>? verifyAvailability(String? storeId) =>
      _ensureOpen?.call(storeId);

  Future<CustomerOrder> call(CheckoutMethod method,
      {String? addressId,
      String? storeId,
      RestaurantTable? table,
      String? offerId,
      String? notes,
      InstaPayDestination? instaPay,
      bool Function()? canSubmit,
      void Function()? onSending}) async {
    if (!method.isConfirmed ||
        (offerId != null && !isCatalogId(offerId)) ||
        (method == CheckoutMethod.delivery &&
            (addressId == null || !isCatalogId(addressId))) ||
        (method == CheckoutMethod.dineIn &&
            (table == null || table.storeId != storeId))) {
      throw const FailureException(Failure(FailureCode.validation));
    }
    final store = await verifyAvailability(storeId);
    if (!method.isAvailableFor(store)) {
      throw const FailureException(Failure(FailureCode.validation,
          backendCode: 'fulfillment_unavailable'));
    }
    if (instaPay != null && instaPay != store?.instaPay) {
      throw const FailureException(
          Failure(FailureCode.validation, backendCode: 'instapay_unavailable'));
    }
    if (canSubmit?.call() == false) {
      throw const FailureException(Failure(FailureCode.validation));
    }
    onSending?.call();
    final order = await _orders.checkout(
        method: method,
        addressId: method == CheckoutMethod.delivery ? addressId : null,
        tableId: method == CheckoutMethod.dineIn ? table!.id : null,
        offerId: offerId,
        // Tells the restaurant not to collect cash before checking the transfer.
        notes: instaPay == null
            ? notes
            : [
                'الدفع بإنستاباي - راجع التحويل قبل تحصيل أي مبلغ',
                if (notes != null && notes.trim().isNotEmpty) notes.trim(),
              ].join('\n'),
        payWithInstaPay: instaPay != null);
    if (instaPay != null) {
      // Interim: the API saved the order but sent no payment object.
      final total = order.totalAmount;
      if (order.instaPayPayment == null &&
          storeId != null &&
          order.storeId?.toLowerCase() == storeId.toLowerCase() &&
          order.status == 0 &&
          order.userId?.isNotEmpty == true &&
          total != null &&
          total > 0) {
        final pending = order.withInstaPayPayment(InstaPayPayment(
            storeId: storeId,
            destination: instaPay,
            amountMinor: (total * 100).round(),
            status: InstaPayStatus.pending));
        if (pending.validInstaPayPayment != null) return pending;
      }
      final payment = order.validInstaPayPayment;
      if (storeId == null ||
          order.storeId?.toLowerCase() != storeId.toLowerCase() ||
          payment?.status != InstaPayStatus.pending ||
          payment?.destination.matchesTransfer(instaPay) != true ||
          order.status != 0) {
        throw const FailureException(
            Failure(FailureCode.unknown, backendCode: 'instapay_unconfirmed'));
      }
    }
    return order;
  }
}

class GetStoreTablesUseCase {
  const GetStoreTablesUseCase(this._orders, this._menu, this._paging);
  final OrderRepository _orders;
  final GetMenuItemsUseCase _menu;
  final CatalogPaging _paging;

  Future<List<RestaurantTable>> call(String storeId, Cart cart) async {
    await verifyCartStore(storeId, cart);
    return _orders.tables(storeId);
  }

  Future<void> verifyCartStore(String storeId, Cart cart) async {
    const mismatch = FailureException(
        Failure(FailureCode.validation, backendCode: 'unknown_store'));
    final remaining =
        cart.items.map((line) => line.menuItemId.toLowerCase()).toSet();
    if (remaining.isEmpty || !isCatalogId(storeId)) throw mismatch;
    var number = _paging.firstPage;
    while (remaining.isNotEmpty) {
      final page = await _menu(MenuItemQuery(
          storeId: storeId, pageNumber: number, pageSize: _paging.pageSize));
      remaining.removeAll(page.items.map((item) => item.id.toLowerCase()));
      if (remaining.isNotEmpty && !page.hasNextPage) throw mismatch;
      number++;
    }
  }
}

class GetMyOrdersUseCase {
  const GetMyOrdersUseCase(this._orders);
  final OrderRepository _orders;
  Future<OrdersPage> call(int page, int? status) =>
      _orders.myOrders(pageNumber: page, status: status);
}
