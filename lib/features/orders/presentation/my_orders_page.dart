import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/app_content_width.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/di/service_locator.dart';
import '../../../core/notifications/push_notifications_service.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/customer_order.dart';
import '../domain/payment_method.dart';
import 'order_cubits.dart';
import 'order_details_page.dart';
import 'tracking_surface.dart';

class MyOrdersPage extends StatefulWidget {
  const MyOrdersPage({super.key});

  @override
  State<MyOrdersPage> createState() => _MyOrdersPageState();
}

class _MyOrdersPageState extends State<MyOrdersPage> with WidgetsBindingObserver {
  Timer? _refreshTimer;
  StreamSubscription<void>? _pushUpdates;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) => _refreshIfVisible());
    if (sl.isRegistered<PushNotificationsService>()) {
      _pushUpdates = sl<PushNotificationsService>().foregroundUpdates.listen(
        (_) => _refreshIfVisible(),
      );
    }
  }

  void _refreshIfVisible() {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true || !TickerMode.of(context) ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    unawaited(context.read<MyOrdersCubit>().refreshSilently());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshIfVisible();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    unawaited(_pushUpdates?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final cubit = context.read<MyOrdersCubit>();
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(l.orders.myOrders, style: theme.textTheme.titleLarge?.copyWith(
          color: colors.headingText, fontWeight: FontWeight.w800,
        )),
        centerTitle: true,
        backgroundColor: colors.background,
      ),
      body: AppContentWidth(
        child: SafeArea(child: BlocBuilder<MyOrdersCubit, MyOrdersState>(
          builder: (context, state) => Column(children: [
            _OrderStatusFilter(selected: state.status, onChanged: cubit.reload),
            Expanded(child: RefreshIndicator(
              onRefresh: state.page == 0 ? () => cubit.reload(state.status) : cubit.refreshSilently,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                itemCount: state.items.length + 1,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (index < state.items.length) {
                    final order = state.items[index];
                    return _OrderSummaryCard(
                      key: ValueKey(order.id),
                      order: order,
                      onTap: () => Navigator.push(context, MaterialPageRoute<void>(
                        builder: (_) => OrderDetailsPage(order),
                      )),
                    );
                  }
                  if (state.busy) return const Padding(padding: EdgeInsets.all(18),
                    child: Center(child: CircularProgressIndicator()));
                  if (state.failure != null) return TrackingSurface(child: Column(children: [
                    Text(l.orders.failure(state.failure!), textAlign: TextAlign.center),
                    TextButton(onPressed: cubit.loadNext, child: Text(l.cart.retry)),
                  ]));
                  if (state.items.isEmpty) return TrackingSurface(child: Column(children: [
                    Icon(Icons.receipt_long_outlined, size: 34, color: colors.link),
                    const SizedBox(height: 8),
                    Text(l.orders.empty, textAlign: TextAlign.center),
                  ]));
                  if (state.hasNext) return OutlinedButton(onPressed: cubit.loadNext, child: Text(l.orders.more));
                  return const SizedBox.shrink();
                },
              ),
            )),
          ]),
        ))
      ),
    );
  }
}

class _OrderStatusFilter extends StatelessWidget {
  const _OrderStatusFilter({required this.selected, required this.onChanged});
  final int? selected;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      child: Row(children: [
        for (final code in <int?>[null, 0, 1, 2, 3, 4, 5, 6])
          Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: ChoiceChip(
            label: Text(code == null ? l.orders.all : l.orders.statusLabel(code)),
            selected: code == selected,
            onSelected: (_) {
              if (code != selected) onChanged(code);
            },
          )),
      ]),
    );
  }
}

class _OrderSummaryCard extends StatelessWidget {
  const _OrderSummaryCard({required this.order, required this.onTap, super.key});
  final CustomerOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final style = _statusStyle(order.status, theme.brightness == Brightness.dark);
    final name = (l.orders.ar ? order.storeNameAr : order.storeNameEn) ??
        order.storeNameAr ?? order.storeNameEn;
    final orderIcon = switch (order.orderType) {
      0 => Icons.shopping_bag_outlined,
      1 => Icons.table_restaurant_outlined,
      2 => Icons.delivery_dining_rounded,
      _ => Icons.receipt_outlined,
    };
    final quantities = order.items.fold(0, (sum, line) => sum + (line.quantity ?? 0));
    final created = order.createdDateTime?.toLocal();
    return TrackingSurface(padding: EdgeInsets.zero, child: InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 43, height: 43,
              decoration: BoxDecoration(color: colors.iconSurface, borderRadius: BorderRadius.circular(13)),
              child: Icon(orderIcon, color: colors.link),
            ),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name ?? l.orders.methodCode(order.orderType), style: theme.textTheme.titleMedium?.copyWith(
                color: colors.bodyText, fontWeight: FontWeight.w800,
              )),
              if (created != null)
                Text(MaterialLocalizations.of(context).formatMediumDate(created),
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.mutedText)),
            ])),
            const SizedBox(width: 7),
            Flexible(child: DecoratedBox(
              decoration: BoxDecoration(
                color: style.color.withValues(alpha: .12), borderRadius: BorderRadius.circular(30),
              ),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(style.icon, size: 15, color: style.color),
                  const SizedBox(width: 4),
                  Flexible(child: Text(l.orders.statusLabel(order.status),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: style.color, fontWeight: FontWeight.w800,
                    ))),
                ])),
            )),
          ]),
          Divider(height: 19, color: colors.divider),
          Row(children: [
            Expanded(child: Wrap(spacing: 6, runSpacing: 3, children: [
              Text(l.orders.methodCode(order.orderType),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.mutedText)),
              if (order.paymentMethod case final method?)
                Text(
                  switch (method) {
                    PaymentMethod.cash => l.orders.cashOnDelivery,
                    PaymentMethod.instaPay => l.orders.instaPay,
                  },
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.mutedText),
                ),
              if (quantities > 0) Text(l.cart.itemsInCart(quantities),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.mutedText)),
            ])),
            if (order.totalAmount case final amount?)
              Flexible(child: Text(l.cart.amount(amount), textAlign: TextAlign.end,
                style: theme.textTheme.titleSmall?.copyWith(color: colors.headingText, fontWeight: FontWeight.w800))),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: colors.link, textDirection: Directionality.of(context)),
          ]),
        ],
      )),
    ));
  }

  ({Color color, IconData icon}) _statusStyle(int? status, bool dark) {
    final (lightColor, darkColor, icon) = switch (status) {
      0 => (0xff805414, 0xffffce7e, Icons.schedule),
      1 => (0xff255686, 0xff97c8ff, Icons.done_rounded),
      2 => (0xff8b3f19, 0xffffb18a, Icons.soup_kitchen_outlined),
      3 => (0xff684282, 0xffdab3f7, Icons.shopping_bag_outlined),
      4 => (0xff086967, 0xff8ce1d6, Icons.delivery_dining_rounded),
      5 => (0xff286240, 0xffa2e3b3, Icons.check_circle_outline),
      6 => (0xff981d34, 0xffffa6b3, Icons.cancel_outlined),
      _ => (0xff615b57, 0xffcfc6ba, Icons.info_outline),
    };
    return (color: Color(dark ? darkColor : lightColor), icon: icon);
  }
}
