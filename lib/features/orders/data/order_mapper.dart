import '../../../core/payments/insta_pay_destination.dart';
import '../domain/customer_order.dart';
import '../domain/insta_pay_payment.dart';

typedef JsonObject = Map<String, dynamic>;

JsonObject orderObject(Object? value) {
  if (value is! JsonObject) throw const FormatException('Invalid order object');
  return value;
}

List<T> _list<T>(Object? value, T Function(JsonObject) map) {
  if (value == null) return List<T>.empty();
  if (value is! List) throw const FormatException('Invalid order lines');
  return List.unmodifiable(value.map((v) => map(orderObject(v))));
}

String? _text(Map row, List<String> keys) {
  for (final key in keys) {
    final value = row[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}

OrderDriver? _driver(JsonObject row) {
  final details = row['deliveryDriver'] ?? row['driver'] ?? row['assignedDriver'];
  final nested = details is Map ? details : const {};
  final name = _text(nested, ['name', 'driverName', 'fullName']) ??
      _text(row, ['deliveryDriverName', 'driverName', 'assignedDriverName']);
  final phone = _text(nested, ['phoneNumber', 'phone']) ??
      _text(row, ['deliveryDriverPhone', 'driverPhoneNumber', 'driverPhone']);
  final plate = _text(nested, ['motorcycleNumber', 'motorcycle', 'plateNumber']) ??
      _text(row, ['deliveryDriverMotorcycleNumber', 'driverMotorcycleNumber']);
  if (name == null && phone == null && plate == null) return null;
  return OrderDriver(name: name, phone: phone, plate: plate);
}

InstaPayPayment? _readInstaPay(Object? value) {
  if (value is! JsonObject || value['currency'] != 'EGP') return null;
  final storeId = _text(value, ['storeId']);
  final recipient = _text(value, ['recipient']);
  final amount = value['amountMinor'];
  final status = switch (value['status']) {
    'pending' => InstaPayStatus.pending,
    'verified' => InstaPayStatus.verified,
    'rejected' => InstaPayStatus.rejected,
    _ => null,
  };
  if (storeId == null || recipient == null || amount is! int || amount <= 0 || status == null) {
    return null;
  }
  final destination = InstaPayDestination.tryParse(
    _text(value, ['link']),
    recipient: recipient,
    recipientName: _text(value, ['recipientName']),
  );
  if (destination == null) return null;
  return InstaPayPayment(storeId: storeId, destination: destination, amountMinor: amount, status: status);
}

CustomerOrder readOrder(Object? value) {
  final j = orderObject(value);
  final id = j['id'];
  if (id is! String || id.trim().isEmpty) {
    throw const FormatException('Missing order ID');
  }
  return CustomerOrder(
    id: id, userId: j['userId'] as String?, storeId: j['storeId'] as String?,
    storeNameAr: j['storeNameAr'] as String?, storeNameEn: j['storeNameEn'] as String?,
    orderType: j['orderType'] as int?, status: j['status'] as int?,
    addressId: j['addressId'] as String?, tableId: j['tableId'] as String?,
    tableName: j['tableName'] as String?, notes: j['notes'] as String?,
    subTotal: j['subTotal'] as num?, deliveryFee: j['deliveryFee'] as num?,
    offerId: j['offerId'] as String?, discountAmount: j['discountAmount'] as num?,
    taxAmount: j['taxAmount'] as num?,
    totalAmount: j['totalAmount'] as num?, commissionRate: j['commissionRate'] as num?,
    commissionAmount: j['commissionAmount'] as num?,
    isCommissionCollected: j['isCommissionCollected'] as bool?,
    createdDateTime: DateTime.tryParse(j['createdDateTime'] as String? ?? ''),
    driver: j['orderType'] == 2 ? _driver(j) : null,
    tableCapacity: j['tableCapacity'] is int ? j['tableCapacity'] as int : null,
    instaPayPayment: _readInstaPay(j['instaPayPayment']),
    items: _list(j['items'], (line) => OrderLine(
      imageUrl: _text(line, ['imageUrl', 'menuItemImageUrl', 'image', 'imagePath']),
      id: line['id'] as String?, menuItemId: line['menuItemId'] as String?,
      nameAr: line['nameAr'] as String?, nameEn: line['nameEn'] as String?,
      menuItemOptionId: line['menuItemOptionId'] as String?,
      optionNameAr: line['optionNameAr'] as String?, optionNameEn: line['optionNameEn'] as String?,
      optionPrice: line['optionPrice'] as num?, unitPrice: line['unitPrice'] as num?,
      quantity: line['quantity'] as int?, lineTotal: line['lineTotal'] as num?,
      addons: _list(line['addons'], (addon) => OrderAddon(
        id: addon['id'] as String?, nameAr: addon['nameAr'] as String?,
        nameEn: addon['nameEn'] as String?, price: addon['price'] as num?,
      )),
    )),
  );
}

List<RestaurantTable> readTables(Object? value, String storeId) {
  if (value is! List) throw const FormatException('Expected table list');
  final tables = <String, RestaurantTable>{};
  for (final row in value) {
    final j = orderObject(row);
    final id = j['id'];
    final owner = j['storeId'];
    if (id is! String || id.trim().isEmpty || owner is! String) {
      throw const FormatException('Table identity unavailable');
    }
    if (owner.toLowerCase() != storeId.toLowerCase() || j['isActive'] == false) continue;
    tables[id] = RestaurantTable(id: id, storeId: storeId,
        name: j['name'] as String?, capacity: j['capacity'] as int?);
  }
  return List.unmodifiable(tables.values);
}

OrdersPage readOrdersPage(Object? value, int expectedPage) {
  final j = orderObject(value);
  if (j['items'] is! List || j['pageNumber'] != expectedPage ||
      j['hasNextPage'] is! bool) {
    throw const FormatException('Invalid order page');
  }
  return OrdersPage(_list(j['items'], readOrder), expectedPage, j['hasNextPage'] as bool);
}
