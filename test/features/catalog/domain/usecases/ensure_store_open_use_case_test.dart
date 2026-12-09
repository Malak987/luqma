import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/error/failures.dart';
import 'package:luqma_app/features/catalog/domain/entities/store.dart';
import 'package:luqma_app/features/catalog/domain/repositories/store_details_repository.dart';
import 'package:luqma_app/features/catalog/domain/usecases/ensure_store_open_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_store_details_use_case.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';
import 'package:luqma_app/features/orders/domain/payment_method.dart';

class _Details implements StoreDetailsRepository {
  bool? open = true;
  bool active = true;
  bool offline = false;
  bool? force;

  @override
  StoreDetailsSnapshot? cached(String id, StoreDetailsLocation? location) =>
      throw StateError('Use the latest server status');

  @override
  Future<StoreDetailsSnapshot> get(String id,
      {StoreDetailsLocation? location, bool force = false}) async {
    this.force = force;
    if (offline) throw StateError('Offline');
    return StoreDetailsSnapshot(
        Store(
          id: id,
          nameAr: '',
          nameEn: '',
          mainCategoryId: '',
          isActive: active,
          isOpenNow: open,
          openTime: '19:00:00',
          closeTime: '02:00:00',
        ),
        DateTime.utc(2026));
  }
}

class _Orders extends Fake implements OrderRepository {
  int submissions = 0;

  @override
  Future<CustomerOrder> checkout({
    required CheckoutMethod method,
    required PaymentMethod paymentMethod,
    String? addressId,
    String? tableId,
    String? offerCode,
    String? notes,
  }) async {
    submissions++;
    return const CustomerOrder(id: 'receipt', items: []);
  }
}

void main() {
  test(
      'server status controls overnight availability and missing data fails closed',
      () async {
    final details = _Details();
    final ensureOpen = EnsureStoreOpenUseCase(GetStoreDetailsUseCase(details));
    await ensureOpen('store');
    expect(details.force, isTrue);
    Matcher failsWith(String code) => throwsA(isA<FailureException>()
        .having((error) => error.failure.backendCode, 'reason', code));
    details.open = false;
    await expectLater(
        ensureOpen('store'), failsWith(EnsureStoreOpenUseCase.closedCode));
    details.open = null;
    await expectLater(
        ensureOpen('store'), failsWith(EnsureStoreOpenUseCase.unknownCode));
    details.offline = true;
    await expectLater(
        ensureOpen('store'), failsWith(EnsureStoreOpenUseCase.unknownCode));
    await expectLater(
        ensureOpen(null), failsWith(EnsureStoreOpenUseCase.unknownCode));
  });
  test('checkout revalidates availability after the review loads', () async {
    final orders = _Orders();
    final details = _Details();
    final place = PlaceOrderUseCase(orders,
        ensureOpen: EnsureStoreOpenUseCase(GetStoreDetailsUseCase(details)));
    await place.verifyAvailability('store');
    details.open = false;
    await expectLater(
        place(CheckoutMethod.pickup, paymentMethod: PaymentMethod.cash, storeId: 'store'),
        throwsA(isA<FailureException>().having(
            (error) => error.failure.backendCode,
            'reason',
            EnsureStoreOpenUseCase.closedCode)));
    expect(orders.submissions, 0);
  }, skip: !CheckoutMethod.pickup.isConfirmed);
}
