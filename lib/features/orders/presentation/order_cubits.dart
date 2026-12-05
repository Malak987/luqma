import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../cart/domain/entities/cart.dart';
import '../../cart/presentation/cubit/cart_cubit.dart';
import '../domain/customer_order.dart';
import '../domain/order_repository.dart';

class CheckoutState {
  const CheckoutState({this.busy = false, this.order, this.failure,
      this.checkHistory = false});
  final bool busy, checkHistory;
  final CustomerOrder? order;
  final Failure? failure;
}

class CheckoutCubit extends Cubit<CheckoutState> {
  CheckoutCubit(this._place, this.loadTables) : super(const CheckoutState());
  final GetStoreTablesUseCase loadTables;
  final PlaceOrderUseCase _place;

  Future<void> submit(CartCubit cart, Cart reviewed, CheckoutMethod method,
      {String? addressId, RestaurantTable? table, String? notes}) async {
    if (state.busy || state.order != null || state.checkHistory || !method.isConfirmed) return;
    emit(const CheckoutState(busy: true));
    var sent = false;
    try {
      final receipt = await cart.submitReviewedCart(reviewed, () async {
        final storeId = cart.storeHint;
        if (method == CheckoutMethod.dineIn) {
          if (storeId == null || table == null || table.storeId != storeId ||
              !(await loadTables(storeId, reviewed)).any((t) => t.id == table.id)) {
            throw const FailureException(Failure(FailureCode.validation, backendCode: 'invalid_table'));
          }
        }
        if (isClosed || cart.isClosed) {
          throw const FailureException(Failure(FailureCode.validation));
        }
        sent = true;
        return _place(method, addressId: addressId, storeId: storeId, table: table, notes: notes);
      });
      if (!isClosed) emit(CheckoutState(order: receipt));
    } catch (error) {
      if (isClosed) return;
      final failure = error is FailureException ? error.failure : const Failure(FailureCode.unknown);
      final uncertain = sent && (failure.code == FailureCode.network || failure.code == FailureCode.unknown);
      emit(CheckoutState(failure: failure, checkHistory: uncertain));
    }
  }
}

class MyOrdersState {
  const MyOrdersState({this.items = const [], this.status, this.page = 0,
      this.hasNext = true, this.busy = false, this.failure});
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
        if (isClosed || generation != _generation || !identical(state, current)) return;
        for (final order in page.items) {
          items[order.id] = order;
        }
        hasNext = page.hasNextPage;
      }
      final refreshed = items.values.toList(growable: false);
      if (current.page == pageNumber && current.hasNext == hasNext &&
          current.failure == null && listEquals(current.items, refreshed)) return;
      emit(MyOrdersState(items: List.unmodifiable(refreshed),
          status: current.status, page: pageNumber, hasNext: hasNext));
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
    emit(MyOrdersState(items: current.items, status: current.status,
        page: current.page, busy: true));
    try {
      final page = await _getOrders(current.page + 1, current.status);
      if (isClosed || generation != _generation) return;
      final unique = {for (final order in [...current.items, ...page.items]) order.id: order};
      emit(MyOrdersState(items: List.unmodifiable(unique.values), status: current.status,
          page: page.pageNumber, hasNext: page.hasNextPage));
    } catch (error) {
      if (isClosed || generation != _generation) return;
      emit(MyOrdersState(items: current.items, status: current.status, page: current.page,
          failure: error is FailureException ? error.failure : const Failure(FailureCode.unknown)));
    }
  }
}
