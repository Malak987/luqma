import 'dart:async';

import 'package:flutter/widgets.dart';

import '../routing/app_routes.dart';
import 'notification_destination_resolver.dart';
import 'notification_debug_log.dart';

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
    _logQueue('shell_attached');
    _schedule();
    return () {
      if (identical(_navigate, navigate)) {
        _navigate = null;
        _logQueue('shell_detached');
      }
    };
  }

  void open(Map<String, dynamic> data, {
    required String owner,
    required bool Function() isCurrent,
    Future<bool> Function()? confirmSession,
  }) {
    if (!isCurrent()) {
      _logQueue('tap_rejected reason=tap_no_longer_current');
      return;
    }
    fcmDebugData(FcmDebugStage.parse, 'verified_tap', data,
        authenticatedOwner: owner);
    final destination = parseNotificationDestination(data, owner);
    if (destination == null) return;
    final pending = _pending;
    if (pending != null && pending.owner == owner &&
        _sameTarget(pending.destination, destination) && pending.isCurrent()) {
      _logQueue('tap_rejected reason=duplicate_pending_destination');
      return;
    }
    final last = _lastOpened;
    if (last != null && last.owner == owner && _sameTarget(last.destination, destination) &&
        _clock.elapsed - last.time < const Duration(seconds: 2)) {
      _logQueue('tap_rejected reason=duplicate_recent_destination');
      return;
    }
    _pending = _PendingTap(destination, owner, isCurrent, confirmSession);
    _logQueue('tap_queued kind=${destination.kind.name} replaced=${pending != null}');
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
      fcmDebug(FcmDebugStage.route, 'legacy_order_ownership_rejected reason=lookup_failed');
      return false;
    }
  }

  void clear() {
    _pending = null;
    _lastOpened = null;
    _logQueue('queue_cleared');
  }

  void _logQueue(String event) {
    if (!androidFcmDebugEnabled) return;
    fcmDebug(FcmDebugStage.route, '$event pending=${_pending != null} '
        'shellReady=${_navigate != null} draining=$_draining');
  }

  void _schedule() {
    if (_draining || _pending == null || _navigate == null) return;
    _draining = true;
    _logQueue('drain_started');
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
          _logQueue('tap_dropped reason=tap_no_longer_current');
          continue;
        }

        RouteSettings? route;
        try {
          _logQueue('resolver_started kind=${tap.destination.kind.name} '
              'configured=${_resolve != null}');
          route = await _resolve?.call(tap.destination, tap.owner, isCurrent);
        } catch (_) {
          // Unavailable or rejected destination: return to the shell's Home.
          _logQueue('resolver_failed fallback=home reason=resolver_exception');
          if (tap.destination.isLegacyOrder) {
            _logQueue('legacy_order_ownership_rejected reason=lookup_failed');
          }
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
            _logQueue('tap_dropped reason=legacy_session_revalidation_failed');
            continue;
          }
        }
        if (!identical(_pending, tap)) {
          _logQueue('resolver_result_discarded reason=pending_tap_replaced_or_cleared');
          continue;
        }
        if (!tap.isCurrent()) {
          _pending = null;
          _logQueue('tap_dropped reason=session_changed_after_resolution');
          continue;
        }
        if (!identical(_navigate, navigate)) {
          _logQueue('resolver_result_deferred reason=shell_changed');
          continue;
        }
        _pending = null;
        _lastOpened = (owner: tap.owner, destination: tap.destination, time: _clock.elapsed);
        _logQueue('navigation_dispatched kind=${tap.destination.kind.name} '
            'result=${route == null ? 'home' : 'resolved_route'}');
        navigate(route);
      }
    } finally {
      _draining = false;
      _logQueue('drain_finished');
    }
  }
}
