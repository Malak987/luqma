import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../../core/payments/insta_pay_destination.dart';
import '../domain/payment_method.dart';
import '../../cart/domain/entities/cart.dart';
import '../../cart/domain/entities/delivery_quote.dart';
import '../../address/domain/entities/address.dart';
import '../../address/domain/usecases/get_my_addresses_use_case.dart';
import '../../catalog/domain/usecases/get_store_details_use_case.dart';
import '../../catalog/domain/entities/store.dart';
import '../../catalog/domain/usecases/get_stores_use_case.dart';
import '../../cart/presentation/cubit/cart_cubit.dart';
import '../domain/customer_order.dart';
import '../domain/order_repository.dart';
import '../../offers/domain/store_offer.dart';
import '../../offers/domain/store_offers_repository.dart';

class CheckoutState {
  const CheckoutState({
    this.busy = false,
    this.order,
    this.failure,
    this.checkHistory = false,
    this.usesInstaPay = false,
  });
  final bool busy, checkHistory, usesInstaPay;
  final CustomerOrder? order;
  final Failure? failure;
}

class CheckoutCubit extends Cubit<CheckoutState> {
  CheckoutCubit(
    this._place,
    this.loadTables, {
    GetStoreDetailsUseCase? getStore,
    GetStoresUseCase? getStores,
    GetMyAddressesUseCase? getAddresses,
    GetStoreOffersUseCase? getOffers,
    GetStoreOfferUseCase? getOffer,
  })  : _getStore = getStore,
        _getStores = getStores,
        _getAddresses = getAddresses,
        _getOffers = getOffers,
        _getOffer = getOffer,
        super(const CheckoutState());
  final GetStoreTablesUseCase loadTables;
  final PlaceOrderUseCase _place;
  final GetStoreDetailsUseCase? _getStore;
  final GetStoresUseCase? _getStores;
  final GetMyAddressesUseCase? _getAddresses;
  final GetStoreOffersUseCase? _getOffers;
  final GetStoreOfferUseCase? _getOffer;

  Future<Store>? verifyAvailability(String? storeId) =>
      _place.verifyAvailability(storeId);

  Future<List<StoreOffer>> offersFor(String storeId) =>
      _getOffers?.call(storeId: storeId) ?? Future.value(const <StoreOffer>[]);

  Future<void> _verifyOffer(
      StoreOffer offer, String? storeId, CheckoutMethod method) async {
    const unavailable = FailureException(
      Failure(FailureCode.validation, backendCode: 'offer_unavailable'),
    );
    final getOffer = _getOffer;
    if (getOffer == null || storeId == null || !offer.belongsTo(storeId)) {
      throw unavailable;
    }
    final current = await getOffer(offer.id, storeId: storeId);
    if (current.discountPercentage != offer.discountPercentage ||
        current.isFreeDelivery != offer.isFreeDelivery ||
        (current.discountPercentage == 0 &&
            method != CheckoutMethod.delivery)) {
      throw unavailable;
    }
  }

  Future<DeliveryQuote?> quoteDelivery(String storeId, Address address,
      {bool includeTiming = true}) async {
    final getStore = _getStore;
    final getStores = _getStores;
    if (getStore == null || getStores == null) return null;
    final store = (await getStore(storeId)).store;
    if (store.isDelivery == false) return null;
    final destination =
        (latitude: address.latitude, longitude: address.longitude);
    final trip =
        includeTiming ? await getStores.deliveryTrip(store, destination) : null;
    final meters = trip?.distanceMeters ??
        await getStores.deliveryDistance(store, destination);
    return meters == null
        ? null
        : DeliveryQuote(
            distanceMeters: meters,
            duration: trip?.duration,
            baseFee: store.deliveryFee,
          );
  }

  Future<void> _verifyDelivery(String? storeId, String? addressId,
      Cart reviewed, num? reviewedFee) async {
    final getAddresses = _getAddresses;
    if (getAddresses == null) return;
    final addresses = await getAddresses();
    final address = addresses
        .where((entry) => entry.id.toLowerCase() == addressId?.toLowerCase())
        .firstOrNull;
    if (storeId == null || address == null) {
      throw const FailureException(Failure(FailureCode.validation,
          backendCode: 'outside_delivery_area'));
    }
    await loadTables.verifyCartStore(storeId, reviewed);
    final quote = await quoteDelivery(storeId, address, includeTiming: false);
    if (quote == null ||
        quote.distanceMeters > GetStoresUseCase.maximumDeliveryMeters) {
      throw const FailureException(Failure(FailureCode.validation,
          backendCode: 'outside_delivery_area'));
    }
    if (quote.estimatedFee == null) {
      throw const FailureException(Failure(FailureCode.validation,
          backendCode: 'delivery_quote_unavailable'));
    }
    if (reviewedFee != null && reviewedFee != quote.estimatedFee) {
      throw const FailureException(Failure(FailureCode.validation,
          backendCode: 'delivery_quote_changed'));
    }
  }

  Future<void> submit(CartCubit cart, Cart reviewed, CheckoutMethod method,
      {String? addressId,
      RestaurantTable? table,
      String? notes,
      num? reviewedDeliveryFee,
      StoreOffer? offer,
      PaymentMethod paymentMethod = PaymentMethod.cash,
      InstaPayDestination? instaPayDestination}) async {
    if (state.busy ||
        state.order != null ||
        state.checkHistory ||
        !method.isConfirmed) return;
    emit(const CheckoutState(busy: true));
    var sent = false;
    try {
      final receipt = await cart.submitReviewedCart(reviewed, () async {
        final storeId = cart.storeHint;
        if (method == CheckoutMethod.pickup && _getStore != null) {
          if (storeId == null) {
            throw const FailureException(
              Failure(FailureCode.validation, backendCode: 'unknown_store'),
            );
          }
          await loadTables.verifyCartStore(storeId, reviewed);
        }
        if (method == CheckoutMethod.delivery) {
          await _verifyDelivery(
              storeId, addressId, reviewed, reviewedDeliveryFee);
        }
        if (method == CheckoutMethod.dineIn) {
          if (storeId == null ||
              table == null ||
              table.storeId != storeId ||
              !(await loadTables(storeId, reviewed))
                  .any((t) => t.id == table.id)) {
            throw const FailureException(
                Failure(FailureCode.validation, backendCode: 'invalid_table'));
          }
        }
        if (offer != null) await _verifyOffer(offer, storeId, method);
        if (isClosed || cart.isClosed) {
          throw const FailureException(Failure(FailureCode.validation));
        }
        return _place(method,
            paymentMethod: paymentMethod,
            addressId: addressId,
            storeId: storeId,
            table: table,
            offerCode: offer?.code,
            notes: notes,
            instaPayDestination: instaPayDestination,
            canSubmit: () =>
                !isClosed && !cart.isClosed && cart.storeHint == storeId,
            onSending: () => sent = true);
      });
      if (!isClosed) {
        emit(CheckoutState(
            order: receipt,
            usesInstaPay: paymentMethod == PaymentMethod.instaPay));
      }
    } catch (error) {
      if (isClosed) return;
      final failure = error is FailureException
          ? error.failure
          : const Failure(FailureCode.unknown);
      final uncertain = sent &&
          (failure.code == FailureCode.network ||
              failure.code == FailureCode.unknown);
      emit(CheckoutState(failure: failure, checkHistory: uncertain));
    }
  }
}

class MyOrdersState {
  const MyOrdersState(
      {this.items = const [],
      this.status,
      this.page = 0,
      this.hasNext = true,
      this.busy = false,
      this.failure});
  final List<CustomerOrder> items;
  final int? status;
  final int page;
  final bool hasNext, busy;
  final Failure? failure;
}

class MyOrdersCubit extends Cubit<MyOrdersState> {
  MyOrdersCubit(this._getOrders) : super(const MyOrdersState());
  final GetMyOrdersUseCase _getOrders;
  int _generation = 0;
  bool _refreshing = false;

  Future<void> reload(int? status) {
    _generation++;
    emit(MyOrdersState(status: status));
    return loadNext();
  }

  Future<void> refreshSilently() async {
    if (_refreshing || isClosed || state.busy || state.page == 0) return;
    final current = state;
    final generation = _generation;
    _refreshing = true;
    try {
      final items = <String, CustomerOrder>{};
      var hasNext = true;
      var pageNumber = 0;
      while (hasNext && pageNumber < current.page) {
        final page = await _getOrders(++pageNumber, current.status);
        if (isClosed || generation != _generation || !identical(state, current))
          return;
        for (final order in page.items) {
          items[order.id] = order;
        }
        hasNext = page.hasNextPage;
      }
      final refreshed = items.values.toList(growable: false);
      if (current.page == pageNumber &&
          current.hasNext == hasNext &&
          current.failure == null &&
          listEquals(current.items, refreshed)) return;
      emit(MyOrdersState(
          items: List.unmodifiable(refreshed),
          status: current.status,
          page: pageNumber,
          hasNext: hasNext));
    } catch (_) {
      // Keep the existing list on a transient background refresh failure.
    } finally {
      _refreshing = false;
    }
  }

  Future<void> loadNext() async {
    final current = state;
    if (current.busy || !current.hasNext) return;
    final generation = _generation;
    emit(MyOrdersState(
        items: current.items,
        status: current.status,
        page: current.page,
        busy: true));
    try {
      final page = await _getOrders(current.page + 1, current.status);
      if (isClosed || generation != _generation) return;
      final unique = {
        for (final order in [...current.items, ...page.items]) order.id: order
      };
      emit(MyOrdersState(
          items: List.unmodifiable(unique.values),
          status: current.status,
          page: page.pageNumber,
          hasNext: page.hasNextPage));
    } catch (error) {
      if (isClosed || generation != _generation) return;
      emit(MyOrdersState(
          items: current.items,
          status: current.status,
          page: current.page,
          failure: error is FailureException
              ? error.failure
              : const Failure(FailureCode.unknown)));
    }
  }
}
