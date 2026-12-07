import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../address/domain/usecases/get_my_addresses_use_case.dart';
import '../../catalog/data/datasources/google_store_route_distance.dart';
import '../../catalog/domain/queries/store_query.dart';
import '../../catalog/domain/entities/store.dart';
import '../../catalog/domain/usecases/get_store_details_use_case.dart';
import 'order_progress_map.dart';
import 'order_tracking_cubit.dart';
import 'tracking_surface.dart';

const _stageIcons = [
  Icons.receipt_long_rounded,
  Icons.done_rounded,
  Icons.soup_kitchen_outlined,
  Icons.shopping_bag_outlined,
  Icons.delivery_dining_rounded,
  Icons.inventory_2_outlined,
];

class OrderTracking extends StatelessWidget {
  const OrderTracking({
    required this.status,
    required this.orderType,
    required this.storeId,
    required this.addressId,
    required this.observedReady,
    super.key,
  });

  final int? status, orderType;
  final String? storeId, addressId;
  final DateTime? observedReady;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).orders;
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final String title = switch ((orderType, status)) {
      (2, 3) => copy.ar ? 'تم التحضير' : 'Ready for delivery',
      (2, 4) => copy.ar ? 'جاري توصيل طلبك' : 'Your order is on the way',
      _ => copy.statusLabel(status),
    };
    return TrackingSurface(
      radius: 20,
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        Expanded(
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: theme.textTheme.titleLarge?.copyWith(
                    color: colors.headingText, fontWeight: FontWeight.w800)),
            if (orderType == 2 && (status == 3 || status == 4)) ...[
              const SizedBox(height: 5),
              _DeliveryEstimate(
                key: ValueKey((storeId, addressId)),
                storeId: storeId,
                addressId: addressId,
                observedReady: observedReady,
              ),
            ],
          ],
        )),
        const SizedBox(width: 12),
        SizedBox(
            width: 94,
            height: 86,
            child: Stack(alignment: Alignment.bottomCenter, children: [
              Container(
                  width: 94,
                  height: 21,
                  decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: .22),
                      borderRadius:
                          const BorderRadius.all(Radius.elliptical(47, 11)))),
              Image.asset('assets/brand/delivery_bag.png',
                  width: 64,
                  height: 83,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true),
            ])),
      ]),
    );
  }
}

class OrderProgressPanel extends StatelessWidget {
  const OrderProgressPanel(
      {required this.status, required this.orderType, super.key});
  final int? status, orderType;

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    final delivery = orderType == 2;
    if (status == null ||
        status < 0 ||
        status > 5 ||
        ![0, 1, 2].contains(orderType) ||
        (!delivery && status == 4)) {
      return const SizedBox.shrink();
    }
    final copy = AppLocalizations.of(context).orders;
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final stages = delivery ? [0, 1, 2, 3, 4, 5] : [0, 1, 2, 3, 5];
    final labels = copy.ar
        ? [
            'استلام الطلب',
            'التأكيد',
            'التحضير',
            'تم التحضير',
            'في الطريق',
            'التسليم'
          ]
        : [
            'Received',
            'Confirmed',
            'Preparing',
            'Ready',
            'On the way',
            'Delivered'
          ];
    final update = switch (status) {
      0 => copy.ar
          ? 'في انتظار تأكيد المطعم'
          : 'Waiting for the restaurant to confirm',
      1 => copy.ar ? 'المطعم أكد طلبك' : 'The restaurant confirmed your order',
      2 => copy.ar
          ? 'يتم الآن تحضير طلبك في المطعم'
          : 'The restaurant is preparing your order',
      _ => copy.statusLabel(status),
    };
    return TrackingSurface(
        child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final minimumStepWidth = 66 * scale.clamp(1.0, 2.0).toDouble();
          final fitWidth = constraints.maxWidth / stages.length;
          final tileWidth =
              fitWidth < minimumStepWidth ? minimumStepWidth : fitWidth;
          final steps = [
            for (final code in stages)
              SizedBox(
                width: tileWidth,
                child: Semantics(
                  label: copy.statusLabel(code),
                  selected: code == status,
                  child: ExcludeSemantics(
                      child: Column(children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: code <= status
                            ? colors.primary
                            : colors.iconSurface,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color:
                                code == status ? colors.accent : colors.border),
                      ),
                      child: Icon(_stageIcons[code],
                          size: 18,
                          color:
                              code <= status ? colors.onPrimary : colors.link),
                    ),
                    const SizedBox(height: 6),
                    Text(labels[code],
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: code == status
                              ? colors.headingText
                              : colors.mutedText,
                          fontWeight: code == status
                              ? FontWeight.w800
                              : FontWeight.w500,
                        )),
                  ])),
                ),
              ),
          ];
          return SingleChildScrollView(
            key: const Key('order_progress_stages'),
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tileWidth * stages.length,
              child: Stack(children: [
                PositionedDirectional(
                  top: 17,
                  start: tileWidth / 2,
                  end: tileWidth / 2,
                  child: ColoredBox(
                    color: colors.border,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FractionallySizedBox(
                        widthFactor:
                            stages.indexOf(status) / (stages.length - 1),
                        child: ColoredBox(
                          color: colors.primary,
                          child: const SizedBox(height: 2),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: steps),
              ]),
            ),
          );
        }),
        if (delivery) ...[
          const SizedBox(height: 8),
          OrderProgressMap(status: status),
        ],
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
              color: Color.alphaBlend(
                  colors.primary.withValues(alpha: .09), colors.surface),
              borderRadius: BorderRadius.circular(12)),
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(children: [
                Icon(_stageIcons[status], color: colors.link, size: 21),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(update,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.headingText,
                            fontWeight: FontWeight.w700))),
              ])),
        ),
      ],
    ));
  }
}

class _DeliveryEstimate extends StatefulWidget {
  const _DeliveryEstimate({
    required this.storeId,
    required this.addressId,
    required this.observedReady,
    super.key,
  });

  final String? storeId, addressId;
  final DateTime? observedReady;

  @override
  State<_DeliveryEstimate> createState() => _DeliveryEstimateState();
}

class _DeliveryEstimateState extends State<_DeliveryEstimate> {
  StoreRoadTrip? _trip;
  Store? _store;
  int? _storeMinutes;
  DateTime? _updatedAt;
  DateTime? _lastRouteAttempt;
  (StoreOrigin, StoreOrigin)? _points;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<(StoreOrigin, StoreOrigin)?> _loadPoints(Store store) async {
    final addresses = await sl<GetMyAddressesUseCase>()();
    final id = widget.addressId!.toLowerCase();
    final address =
        addresses.where((entry) => entry.id.toLowerCase() == id).firstOrNull;
    if (address == null || !mounted) return null;
    final destination =
        (latitude: address.latitude, longitude: address.longitude);
    if (!isValidStoreOrigin(destination)) return null;
    if (!store.hasUsableCoordinates) return null;
    return (
      (latitude: store.latitude!, longitude: store.longitude!),
      destination
    );
  }

  Future<void> _refresh({bool force = false}) async {
    if (_loading ||
        widget.storeId == null ||
        !sl.isRegistered<GetStoreDetailsUseCase>()) return;
    final now = DateTime.now();
    final lastAttempt = _lastRouteAttempt;
    if (!force &&
        lastAttempt != null &&
        now.difference(lastAttempt) < const Duration(minutes: 1)) return;
    _lastRouteAttempt = now;
    _loading = true;
    try {
      final store = _store ??=
          (await sl<GetStoreDetailsUseCase>()(widget.storeId!)).store;
      if (!mounted) return;
      final minutes = store.deliveryTimeMinutes;
      if (minutes != null && minutes > 0 && minutes != _storeMinutes) {
        setState(() {
          _storeMinutes = minutes;
        });
      }
      if (widget.addressId == null ||
          !sl.isRegistered<GoogleStoreRouteDistance>()) return;
      final points = _points ??= await _loadPoints(store);
      if (points == null || !mounted) return;
      final trip =
          await sl<GoogleStoreRouteDistance>().roadTrip(points.$1, points.$2);
      if (!mounted || trip == null) return;
      final now = DateTime.now();
      final eta = widget.observedReady?.add(trip.duration);
      final estimateExpired = eta != null &&
          _updatedAt?.isBefore(eta) == true &&
          !now.isBefore(eta);
      if (trip != _trip || estimateExpired) {
        setState(() {
          _trip = trip;
          _updatedAt = now;
        });
      }
    } catch (_) {
      // A transient route error can leave the previous estimate visible.
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final trip = _trip;
    final ready = widget.observedReady;
    final eta = trip != null && ready != null ? ready.add(trip.duration) : null;
    final arrival = eta != null && eta.isAfter(DateTime.now())
        ? MaterialLocalizations.of(context)
            .formatTimeOfDay(TimeOfDay.fromDateTime(eta))
        : null;
    final estimateMinutes =
        trip == null ? _storeMinutes : (trip.duration.inSeconds / 60).ceil();
    final minutes =
        estimateMinutes == null ? null : l.orders.count(estimateMinutes);
    final label = trip != null
        ? (l.orders.ar ? 'مدة الطريق المقدّرة' : 'Estimated drive time')
        : minutes != null
            ? (l.orders.ar
                ? 'المدة المقدّرة من المطعم'
                : 'Restaurant delivery estimate')
            : (l.orders.ar
                ? 'وقت الوصول غير متاح حاليًا'
                : 'Arrival time is currently unavailable');
    return BlocListener<OrderTrackingCubit, OrderTrackingSnapshot>(
      listenWhen: (before, after) => before.refreshCount != after.refreshCount,
      listener: (context, next) =>
          unawaited(_refresh(force: _trip == null && next.refreshCount == 1)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style:
                theme.textTheme.bodySmall?.copyWith(color: colors.mutedText)),
        if (minutes != null) ...[
          const SizedBox(height: 6),
          DecoratedBox(
              decoration: BoxDecoration(
                  color: colors.iconSurface,
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.schedule, size: 16, color: colors.link),
                  const SizedBox(width: 5),
                  Flexible(
                      child: Text(
                          l.orders.ar ? '$minutes دقيقة' : '$minutes min',
                          style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.headingText,
                              fontWeight: FontWeight.w800))),
                ]),
              )),
          const SizedBox(height: 4),
          if (trip != null)
            Text(l.catalog.distanceKm(trip.distanceMeters / 1000),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.mutedText)),
          if (arrival != null)
            Text(
                l.orders.ar
                    ? 'الوصول المتوقع حوالي $arrival'
                    : 'Estimated arrival around $arrival',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.mutedText)),
        ],
      ]),
    );
  }
}
