import '../../../orders/domain/order_repository.dart';
import '../../../orders/presentation/order_cubits.dart';
import '../../../orders/presentation/order_details_page.dart';
import '../../../../core/routing/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../cubit/cart_cubit.dart';
import '../../domain/entities/cart.dart';
import '../../../orders/domain/customer_order.dart';
import '../../../orders/presentation/table_picker.dart';
import '../widgets/cart_checkout_panel.dart';
import '../../../address/domain/entities/address.dart';
import '../../../address/presentation/cubit/address_setup_cubit.dart';
import '../../../address/presentation/cubit/address_setup_state.dart';
import '../../../address/presentation/widgets/address_manager_sheet.dart';

class CheckoutReviewPage extends StatefulWidget {
  const CheckoutReviewPage({super.key});
  @override
  State<CheckoutReviewPage> createState() => _CheckoutReviewPageState();
}

class _CheckoutReviewPageState extends State<CheckoutReviewPage> {
  final _notes = TextEditingController();
  CheckoutMethod _method = CheckoutMethod.values.where((m) => m.isConfirmed).firstOrNull ?? CheckoutMethod.delivery;
  RestaurantTable? _table;
  Cart? _tableCart;
  Address? _submittedAddress;
  Cart? _submittedCart;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cubit = context.read<CheckoutCubit>();
    final checkout = context.watch<CheckoutCubit>().state;
    final cartCubit = context.watch<CartCubit>();
    final state = cartCubit.state;
    final cart = state.cart;
    final addresses = context.watch<AddressSetupCubit?>()?.state;
    final delivery = _method == CheckoutMethod.delivery;
    final address = delivery && addresses?.isPopulated == true ? addresses?.selectedAddress : null;
    final available = cart != null && cart.items.isNotEmpty &&
        cart.items.every((line) => line.isAvailable && !line.isRemoved && line.quantity > 0);
    final storeId = cartCubit.storeHint;
    final dineIn = _method == CheckoutMethod.dineIn;
    final ready = available && _method.isConfirmed && (!delivery || address != null) &&
        (!dineIn || (_table != null && _table!.storeId == storeId && _tableCart == cart)) &&
        !state.isMutating && !state.isSynchronizing && !state.pricesAreStale &&
        !state.isSynchronizationFailure && !state.hasError;
    return BlocListener<CheckoutCubit, CheckoutState>(
      listenWhen: (previous, next) => previous.order == null && next.order != null,
      listener: (context, next) => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => OrderDetailsPage(
          next.order!, confirmed: true, requestedAddress: _submittedAddress,
          selectedTable: _table,
          reviewedCart: _submittedCart,
        )),
      ),
      child: PopScope(canPop: !checkout.busy, child: Scaffold(
        appBar: AppBar(centerTitle: true, title: Text(l.cart.checkout)),
        bottomNavigationBar: cart == null || cart.isEmpty || checkout.checkHistory ? null :
          SafeArea(top: false, child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton.icon(
              icon: const Icon(Icons.check_circle_outline),
              label: Text(l.orders.submit),
              onPressed: !ready || checkout.busy ? null : () {
                _submittedAddress = address;
                _submittedCart = cart;
                cubit.submit(cartCubit, cart, _method, addressId: address?.id,
                    table: dineIn ? _table : null, notes: _notes.text);
              },
            ),
          )),
        body: SafeArea(child: ListView(padding: const EdgeInsets.all(AppSpacing.md), children: [
          if (checkout.busy) const LinearProgressIndicator(),
          if (checkout.checkHistory) ...[
            Text(l.orders.verifyHistory),
            FilledButton(onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.myOrders),
                child: Text(l.orders.myOrders)),
          ] else if (cart == null || cart.items.isEmpty)
            Text(l.cart.emptyTitle)
          else ...[
            Text(l.orders.method, style: Theme.of(context).textTheme.titleLarge),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final method in CheckoutMethod.values)
                ChoiceChip(avatar: Icon(switch (method) {
                      CheckoutMethod.delivery => Icons.delivery_dining,
                      CheckoutMethod.pickup => Icons.shopping_bag_outlined,
                      CheckoutMethod.dineIn => Icons.table_restaurant_outlined,
                    }, size: 18), label: Text(l.orders.methodName(method)), selected: _method == method,
                    onSelected: checkout.busy ? null : (_) => setState(() {
                      _method = method;
                      _table = null;
                    })),
            ]),
            if (!_method.isConfirmed) Text(l.orders.pendingMethods),
            const SizedBox(height: AppSpacing.md),
            if (dineIn) Padding(padding: const EdgeInsets.only(bottom: 8),
              child: Text(l.orders.chooseTable, style: Theme.of(context).textTheme.titleMedium)),
            if (dineIn && storeId == null) Text(l.orders.unknownStore),
            if (dineIn && storeId != null) IgnorePointer(ignoring: checkout.busy,
              child: TablePicker(key: ValueKey((storeId, cart)), storeId: storeId, cart: cart,
                selected: _tableCart == cart ? _table : null,
                onSelected: (value) => setState(() {
                  _table = value;
                  _tableCart = cart;
                })),
            ),
            if (delivery) IgnorePointer(ignoring: checkout.busy, child: const _CartAddressSection()),
            const SizedBox(height: AppSpacing.md),
            Card(child: ExpansionTile(
              leading: const Icon(Icons.shopping_bag_outlined),
              title: Text(l.cart.orderSummary),
              subtitle: Text(l.cart.itemsInCart(cart.totalQuantity)),
              childrenPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              children: [
            for (final line in cart.items) ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(line.nameFor(l.orders.ar)),
              subtitle: Text([
                if (line.optionNameFor(l.orders.ar) case final option?) option,
                ...line.addons.map((addon) => addon.nameFor(l.orders.ar)),
                '${l.orders.count(line.quantity)} × ${l.cart.amount(line.unitPrice)}',
                '${l.cart.lineTotal} · ${l.cart.amount(line.lineTotal)}',
                if (line.isRemoved || !line.isAvailable) l.cart.unavailable,
              ].join(' · ')),
            ),
            ])),
            const SizedBox(height: AppSpacing.sm),
            TextField(controller: _notes, enabled: !checkout.busy, maxLines: 2,
                decoration: InputDecoration(labelText: l.cart.additionalDetails,
                    border: const OutlineInputBorder())),
            const SizedBox(height: AppSpacing.md),
            Card(child: ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(l.cart.payment),
              subtitle: Text(l.orders.cash),
              trailing: const Icon(Icons.check_circle_outline),
            )),
            ListTile(
              leading: const Icon(Icons.confirmation_number_outlined),
              title: Text(l.cart.promoCode),
              subtitle: Text(l.cart.promoUnavailable),
              enabled: false,
            ),
            const SizedBox(height: AppSpacing.sm),
            Card(child: Padding(padding: const EdgeInsets.all(AppSpacing.md),
              child: CartPriceBreakdown(subTotal: cart.subTotal, stale: state.pricesAreStale,
                deliveryRequested: delivery))),

            if (checkout.failure case final failure?) Text(l.orders.failure(failure)),
            if (state.isSynchronizationFailure || state.hasError)
              TextButton(onPressed: () => cartCubit.refresh(force: true), child: Text(l.cart.retry)),
          ],
        ])),
      )),
    );
  }
}

class _CartAddressSection extends StatelessWidget {
  const _CartAddressSection();
  @override
  Widget build(BuildContext context) {
    AddressSetupCubit? cubit;
    try {
      cubit = context.read<AddressSetupCubit>();
    } catch (_) {
      return const SizedBox.shrink();
    }
    return BlocSelector<AddressSetupCubit, AddressSetupState, Address?>(
      bloc: cubit,
      selector: (state) => state.selectedAddress,
      builder: (context, address) {
        final colors = Theme.of(context).extension<AppSemanticColors>() ??
            AppSemanticColors.light;
        final copy = AppLocalizations.of(context).cart;
        final value = address == null
            ? copy.addressNotSelected
            : [address.title, address.city, address.district, address.details]
                .where((s) => s.trim().isNotEmpty)
                .join(' · ');
        return Material(
            color: colors.iconSurface,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () => showAddressManagerSheet(context),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(children: [
                    Icon(Icons.location_on_outlined, color: colors.link),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(copy.savedAddress,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: colors.mutedText)),
                          Text(value,
                              style: Theme.of(context).textTheme.bodyMedium)
                        ])),
                    const SizedBox(width: AppSpacing.xs),
                    Text(copy.changeAddress,
                        style: TextStyle(color: colors.link)),
                  ])),
            ));
      },
    );
  }
}
