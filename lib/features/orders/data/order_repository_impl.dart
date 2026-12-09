import '../../../core/error/failures.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../domain/customer_order.dart';
import '../domain/order_repository.dart';
import '../domain/payment_method.dart';
import 'order_remote_data_source.dart';

class OrderRepositoryImpl implements OrderRepository {
  const OrderRepositoryImpl(this._remote, this._session);
  final OrderRemoteDataSource _remote;
  final SecureStorageService _session;

  @override
  Future<CustomerOrder> checkout({
    required CheckoutMethod method,
    required PaymentMethod paymentMethod,
    String? addressId,
    String? tableId,
    String? offerCode,
    String? notes,
  }) async {
    final user = await _signedInUser();
    final order = await _remote.checkout(
        orderType: method.code,
        paymentMethod: paymentMethod.value,
        addressId: addressId,
        tableId: tableId,
        offerCode: offerCode,
        notes: notes,
        expectedUserId: user);
    await _verifyOwner(user, [order]);
    return order;
  }

  @override
  Future<void> rateStore(String storeId, int rating, String comment) async {
    await _signedInUser();
    await _remote.rateStore(storeId, rating, comment);
  }

  @override
  Future<OrdersPage> myOrders({required int pageNumber, int? status}) async {
    final user = await _signedInUser();
    final page = await _remote.myOrders(pageNumber: pageNumber, status: status);
    await _verifyOwner(user, page.items);
    return page;
  }

  @override
  Future<List<RestaurantTable>> tables(String storeId) => _remote.tables(storeId);

  Future<String> _signedInUser() async {
    final id = await _session.getUserId();
    if (id == null || id.isEmpty || !await _session.hasToken()) {
      throw const FailureException(Failure(FailureCode.invalidCredentials));
    }
    return id.toLowerCase();
  }

  Future<void> _verifyOwner(String user, List<CustomerOrder> orders) async {
    if ((await _session.getUserId())?.toLowerCase() != user ||
        orders.any((order) => order.userId != null && order.userId!.toLowerCase() != user)) {
      throw const FailureException(Failure(FailureCode.unknown));
    }
  }
}
