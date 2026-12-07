import 'package:equatable/equatable.dart';

import 'store_filters.dart';

typedef StoreOrigin = ({double latitude, double longitude});

bool isValidStoreOrigin(StoreOrigin origin) =>
    origin.latitude.isFinite && origin.longitude.isFinite &&
    origin.latitude.abs() <= 90 && origin.longitude.abs() <= 180 &&
    (origin.latitude != 0 || origin.longitude != 0);

class StoreQuery extends Equatable {
  const StoreQuery({
    required this.mainCategoryId,
    required this.pageNumber,
    required this.pageSize,
    this.cuisineId,
    this.origin,
    this.openNowOnly = false,
    this.priceRange,
  });

  final String mainCategoryId;
  final String? cuisineId;
  final StoreOrigin? origin;
  final bool openNowOnly;
  /// Applied by the use case. Store/GetAll does not expose this filter.
  final StorePriceRange? priceRange;
  final int pageNumber;
  final int pageSize;

  @override
  List<Object?> get props => [
        mainCategoryId,
        cuisineId,
        origin,
        openNowOnly,
        priceRange,
        pageNumber,
        pageSize,
      ];
}
