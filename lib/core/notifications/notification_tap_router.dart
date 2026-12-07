import 'dart:async';

import 'package:flutter/widgets.dart';

import '../routing/app_routes.dart';
import 'notification_destination_resolver.dart';
import 'notification_error_log.dart';

typedef NotificationRouteResolver = Future<RouteSettings?> Function(
  NotificationDestination destination,
  String owner,
  bool Function() isCurrent,
);

class _PendingTap {
  const _PendingTap(
    this.destination, this.owner, this.isCurrent, this.confirmSession,
  );

  final NotificationDestination destination;
  final String owner;
  final bool Function() isCurrent;
  final Future<bool> Function()? confirmSession;
}

bool _sameTarget(NotificationDestination a, NotificationDestination b) =>
    a.kind == b.kind && a.orderId == b.orderId &&
    a.restaurantId == b.restaurantId && a.productId == b.productId;

/// Queues verified Android taps until the authenticated shell can navigate.
class NotificationTapRouter {
  NotificationTapRouter({NotificationRouteResolver? resolve}) : _resolve = resolve;

  final NotificationRouteResolver? _resolve;
  final navigatorKey = GlobalKey<NavigatorState>();
  final _clock = Stopwatch()..start();
  ValueChanged<RouteSettings?>? _navigate;
  _PendingTap? _pending;
  ({String owner, NotificationDestination destination, Duration time})? _lastOpened;
  bool _draining = false;

  VoidCallback attach(ValueChanged<RouteSettings?> navigate) {
    _navigate = navigate;
    _schedule();
    return () {
      if (identical(_navigate, navigate)) {
        _navigate = null;
      }
    };
  }

  void open(Map<String, dynamic> data, {
    required String owner,
    required bool Function() isCurrent,
    Future<bool> Function()? confirmSession,
  }) {
    if (!isCurrent()) {
      return;
    }
    final destination = parseNotificationDestination(data, owner);
    if (destination == null) return;
    final pending = _pending;
    if (pending != null && pending.owner == owner &&
        _sameTarget(pending.destination, destination) && pending.isCurrent()) {
      return;
    }
    final last = _lastOpened;
    if (last != null && last.owner == owner && _sameTarget(last.destination, destination) &&
        _clock.elapsed - last.time < const Duration(seconds: 2)) {
      return;
    }
    _pending = _PendingTap(destination, owner, isCurrent, confirmSession);
    _schedule();
  }

  /// Checks ownership for a foreground notice without queuing navigation.
  Future<bool> canPresentLegacyOrder(
    NotificationDestination destination,
    String owner,
    bool Function() isCurrent,
  ) async {
    if (!destination.isLegacyOrder || !isCurrent()) return false;
    try {
      final route = await _resolve?.call(destination, owner, isCurrent);
      return isCurrent() && route?.name == AppRoutes.orderDetails;
    } catch (_) {
      reportAndroidFcmError(AndroidFcmError.legacyOrderLookupFailed);
      return false;
    }
  }

  void clear() {
    _pending = null;
    _lastOpened = null;
  }

  void _schedule() {
    if (_draining || _pending == null || _navigate == null) return;
    _draining = true;
    unawaited(_drain());
  }

  Future<void> _drain() async {
    try {
      while (true) {
        final tap = _pending;
        final navigate = _navigate;
        if (tap == null || navigate == null) break;
        bool isCurrent() => identical(_pending, tap) && tap.isCurrent();
        if (!isCurrent()) {
          _pending = null;
          continue;
        }

        RouteSettings? route;
        try {
          route = await _resolve?.call(tap.destination, tap.owner, isCurrent);
        } catch (_) {
          // Unavailable or rejected destination: return to the shell's Home.
          reportAndroidFcmError(AndroidFcmError.notificationDestinationLookupFailed);
        }
        final confirm = tap.confirmSession;
        if (tap.destination.isLegacyOrder && confirm != null && isCurrent()) {
          var confirmed = false;
          try {
            confirmed = await confirm();
          } catch (_) {
            // Fail closed if the current credentials cannot be read.
          }
          if (!confirmed) {
            if (identical(_pending, tap)) _pending = null;
            continue;
          }
        }
        if (!identical(_pending, tap)) {
          continue;
        }
        if (!tap.isCurrent()) {
          _pending = null;
          continue;
        }
        if (!identical(_navigate, navigate)) {
          continue;
        }
        _pending = null;
        _lastOpened = (owner: tap.owner, destination: tap.destination, time: _clock.elapsed);
        navigate(route);
      }
    } finally {
      _draining = false;
    }
  }
}
