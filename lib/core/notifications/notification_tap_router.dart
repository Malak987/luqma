import 'package:flutter/material.dart';

typedef NotificationRouteResolver = RouteSettings? Function(Map<String, dynamic> data);

/// A backend-specific resolver can be installed when a payload contract exists.
class NotificationTapRouter {
  NotificationTapRouter({NotificationRouteResolver? resolve}) : _resolve = resolve;

  final NotificationRouteResolver? _resolve;
  final navigatorKey = GlobalKey<NavigatorState>();

  void open(Map<String, dynamic> data) {
    final route = _resolve?.call(Map<String, dynamic>.unmodifiable(data));
    if (route?.name case final name?) {
      navigatorKey.currentState?.pushNamed<void>(name, arguments: route!.arguments);
    }
  }
}
