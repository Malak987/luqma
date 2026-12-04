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

  Future<bool> refresh() async {
    if (_refreshing || isClosed) return true;
    _refreshing = true;
    try {
      final getOrders = _getOrders();
      final seen = <String>{};
      for (var page = 1; !isClosed; page++) {
        final result = await getOrders(page, null);
        if (isClosed) return true;
        final previousCount = seen.length;
        for (final order in result.items) {
          if (order.id == state.order.id) {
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
          seen.add(order.id);
        }
        if (!result.hasNextPage || seen.length == previousCount) break;
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      _refreshing = false;
    }
  }
}
