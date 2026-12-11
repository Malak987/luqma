import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/customer_order.dart';
import '../domain/order_repository.dart';

typedef OrderTrackingSnapshot = ({
  CustomerOrder order,
  DateTime? observedReady,
  int refreshCount,
});

class OrderTrackingCubit extends Cubit<OrderTrackingSnapshot> {
  OrderTrackingCubit(this._getOrders, CustomerOrder order)
      : super((order: order, observedReady: null, refreshCount: 0));

  final GetMyOrdersUseCase Function() _getOrders;
  bool _refreshing = false;
  int? _locatedPage;
  int _scanFrom = 1;

  /// Pages read on one refresh before the order has been located.
  ///
  /// A later refresh continues from [_scanFrom] instead of rereading the
  /// whole history every 10 seconds. Once the order is found, only that page,
  /// the next page, and page 1 are read.
  static const int pagesPerScan = 3;

  Future<bool> refresh() async {
    if (_refreshing || isClosed) return true;
    _refreshing = true;
    try {
      final getOrders = _getOrders();
      final located = _locatedPage;
      if (located != null) {
        if (await _read(getOrders, located)) return true;
        if (await _read(getOrders, located + 1)) return true;
        if (located != 1 && await _read(getOrders, 1)) return true;
        return false;
      }
      for (var read = 0; read < pagesPerScan && !isClosed; read++) {
        final page = _scanFrom;
        final result = await getOrders(page, null);
        if (isClosed) return true;
        if (_emitIfPresent(result)) return true;
        if (!result.hasNextPage) {
          _scanFrom = 1;
          return false;
        }
        _scanFrom = page + 1;
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      _refreshing = false;
    }
  }

  Future<bool> _read(GetMyOrdersUseCase getOrders, int page) async {
    final result = await getOrders(page, null);
    if (isClosed) return true;
    return _emitIfPresent(result);
  }

  bool _emitIfPresent(OrdersPage result) {
    for (final order in result.items) {
      if (order.id != state.order.id) continue;
      _locatedPage = result.pageNumber;
      final wasPreparing = (state.order.status ?? 3) < 3;
      emit((
        order: order,
        observedReady: order.status == 3 && wasPreparing
            ? DateTime.now()
            : state.observedReady,
        refreshCount: state.refreshCount + 1,
      ));
      return true;
    }
    return false;
  }
}
