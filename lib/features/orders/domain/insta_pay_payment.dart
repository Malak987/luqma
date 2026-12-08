import 'package:equatable/equatable.dart';

import '../../../core/payments/insta_pay_destination.dart';

enum InstaPayStatus { pending, verified, rejected }

class InstaPayPayment extends Equatable {
  const InstaPayPayment({
    required this.storeId,
    required this.destination,
    required this.amountMinor,
    required this.status,
  });

  final String storeId;
  final InstaPayDestination destination;
  final int amountMinor;
  final InstaPayStatus status;

  static final _decimalEgp = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$');

  String get amountToCopy =>
      '${amountMinor ~/ 100}.${(amountMinor % 100).toString().padLeft(2, '0')}';

  bool matchesOrder(String? store, num? total) {
    if (store == null ||
        store.toLowerCase() != storeId.toLowerCase() ||
        amountMinor <= 0 ||
        total == null) {
      return false;
    }
    final decimal = _decimalEgp.firstMatch(total.toString());
    if (decimal == null) return false;
    final fraction = (decimal[2] ?? '').padRight(2, '0');
    return int.tryParse('${decimal[1]}$fraction') == amountMinor;
  }

  @override
  List<Object> get props => [storeId, destination, amountMinor, status];
}
