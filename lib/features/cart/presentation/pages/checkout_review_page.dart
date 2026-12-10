import '../../../orders/domain/order_repository.dart';
import '../../../orders/domain/payment_method.dart';
import '../../../offers/domain/store_offer.dart';
import '../../../orders/presentation/order_cubits.dart';
import '../../../orders/presentation/order_details_page.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../orders/presentation/insta_pay_eligibility.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/payments/insta_pay_destination.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_content_width.dart';
import '../cubit/cart_cubit.dart';
import '../../domain/entities/cart.dart';
import '../../domain/entities/delivery_quote.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../../catalog/domain/usecases/get_stores_use_case.dart';
import '../../../orders/domain/customer_order.dart';
import '../../../orders/presentation/table_picker.dart';
import '../widgets/cart_store_banner.dart';
import '../widgets/checkout_review_sections.dart';
import '../widgets/checkout_confirmation_dialog.dart';
import '../widgets/checkout_delivery_quote.dart';
import '../widgets/checkout_payment_section.dart';
import '../../../orders/presentation/tracking_surface.dart';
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
  CheckoutMethod _method =
      CheckoutMethod.values.where((m) => m.isConfirmed).firstOrNull ??
          CheckoutMethod.delivery;
  RestaurantTable? _table;
  Cart? _tableCart;
  Address? _submittedAddress;
  Cart? _submittedCart;
  (String, Address)? _quoteTarget;
  Future<DeliveryQuote?>? _quote;
  String? _offerStore;
  StoreOffer? _selectedOffer;
  Future<List<StoreOffer>>? _offers;
  bool _confirming = false;
  Future<(Store?, Failure?)>? _availability;
  (CheckoutCubit, String?)? _availabilityTarget;
  InstaPayDestination? _instaPay;

  Future<(Store?, Failure?)>? _checkStore(CheckoutCubit cubit, String? id) {
    final check = cubit.verifyAvailability(id);
    return check?.then<(Store?, Failure?)>((store) => (store, null),
        onError: (Object error) => (
              null,
              error is FailureException
                  ? error.failure
                  : const Failure(FailureCode.unknown)
            ));
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<bool> _confirmSend(InstaPayDestination? instaPay) async {
    if (_confirming) return false;
    _confirming = true;
    try {
      return await showDialog<bool>(
            context: context,
            builder: (_) => CheckoutConfirmationDialog(instaPay: instaPay),
          ) ??
          false;
    } finally {
      _confirming = false;
    }
  }

  Future<void> _refresh() async {
    final cartCubit = context.read<CartCubit>();
    await cartCubit.refresh(force: true);
    if (!mounted) return;
    final cubit = context.read<CheckoutCubit>();
    final storeId = cartCubit.storeHint;
    setState(() {
      _availability = _checkStore(cubit, storeId);
      if (storeId != null) {
        _offers = cubit.offersFor(storeId);
      }
      _quoteTarget = null;
      _quote = null;
    });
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
    final available = cart != null &&
        cart.items.isNotEmpty &&
        cart.items.every(
            (line) => line.isAvailable && !line.isRemoved && line.quantity > 0);
    final storeId = cartCubit.storeHint;
    if (_availabilityTarget != (cubit, storeId) && available) {
      _availabilityTarget = (cubit, storeId);
      _availability = _checkStore(cubit, storeId);
    }
    if (_offerStore != storeId) {
      _offerStore = storeId;
      _selectedOffer = null;
      _instaPay = null;
      _offers = storeId == null ? null : cubit.offersFor(storeId);
    }
    final offer = _selectedOffer;
    final storeCheck = _availability;
    return FutureBuilder<(Store?, Failure?)>(
        future: storeCheck,
        builder: (context, storeStatus) {
          final (snapshot, blocked) = storeStatus.data ?? (null, null);
          final storeVerified = storeCheck == null ||
              (storeStatus.connectionState == ConnectionState.done &&
                  blocked == null);
          final store = storeVerified ? snapshot : null;
          final methods = storeVerified
              ? CheckoutMethod.values
                  .where((method) => method.isAvailableFor(store))
                  .toSet()
              : const <CheckoutMethod>{};
          final preferredMethod = _method;
          final method = methods.contains(preferredMethod)
              ? preferredMethod
              : methods.firstOrNull;
          final destination = store?.instaPay;
          final instaPay = _instaPay;
          final delivery = method == CheckoutMethod.delivery;
          final dineIn = method == CheckoutMethod.dineIn;
          final address = delivery && addresses?.isPopulated == true
              ? addresses?.selectedAddress
              : null;
          final target = storeId == null || address == null || !storeVerified
              ? null
              : (storeId, address);
          if (_quoteTarget != target) {
            _quoteTarget = target;
            _quote = target == null
                ? null
                : cubit.quoteDelivery(target.$1, target.$2);
          }
          final ready = available &&
              (instaPay == null || instaPay == destination) &&
              (!delivery || address != null) &&
              (!dineIn ||
                  (_table?.storeId == storeId &&
                      _tableCart == cart &&
                      _table != null)) &&
              !state.isMutating &&
              !state.isSynchronizing &&
              !state.pricesAreStale &&
              !state.isSynchronizationFailure &&
              !state.hasError;
          return BlocListener<CheckoutCubit, CheckoutState>(
            listenWhen: (previous, next) =>
                previous.order == null && next.order != null,
            listener: (context, next) {
              final order = next.order!;
              final addressAtSubmit = _submittedAddress;
              final tableAtSubmit = _table;
              final cartAtSubmit = _submittedCart;
              final payingWithInstaPay = next.usesInstaPay;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(payingWithInstaPay
                    ? l.orders.instaPayOrderPlaced
                    : l.orders.success)),
              );
              Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                builder: (_) => OrderDetailsPage(order,
                    confirmed: true,
                    openInstaPayOnArrival: payingWithInstaPay,
                    requestedAddress: addressAtSubmit,
                    selectedTable: tableAtSubmit,
                    reviewedCart: cartAtSubmit),
              ));
            },
            child: PopScope(
                canPop: !checkout.busy,
                child: Scaffold(
                  appBar:
                      AppBar(centerTitle: true, title: Text(l.cart.checkout)),
                  bottomNavigationBar: cart == null ||
                          cart.isEmpty ||
                          checkout.checkHistory
                      ? null
                      : FutureBuilder<DeliveryQuote?>(
                          future: _quote,
                          builder: (context, snapshot) {
                            final quote = snapshot.data;
                            if (delivery &&
                                (snapshot.connectionState !=
                                        ConnectionState.done ||
                                    quote == null ||
                                    quote.distanceMeters >
                                        GetStoresUseCase
                                            .maximumDeliveryMeters ||
                                    quote.estimatedFee == null))
                              return const SizedBox.shrink();
                            return AppContentWidth(
                                child: SafeArea(
                                    top: false,
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 8, 16, 12),
                                      child: FilledButton.icon(
                                        icon: const Icon(
                                            Icons.check_circle_outline),
                                        label: Text(l.orders.submit),
                                        onPressed: !ready ||
                                                !storeVerified ||
                                                method == null ||
                                                checkout.busy
                                            ? null
                                            : () async {
                                                final table =
                                                    dineIn ? _table : null;
                                                final notes = _notes.text;
                                                final quoted = _quote;
                                                if (!await ensureOrderEligible(
                                                    context,
                                                    instaPay:
                                                        instaPay != null)) return;
                                                if (!mounted) return;
                                                if (!await _confirmSend(
                                                        instaPay) ||
                                                    !mounted ||
                                                    cubit.isClosed ||
                                                    cartCubit.isClosed ||
                                                    cubit.state.busy) return;
                                                final addressState = context
                                                    .read<AddressSetupCubit?>()
                                                    ?.state;
                                                final latestAddress = delivery &&
                                                        addressState
                                                                ?.isPopulated ==
                                                            true
                                                    ? addressState
                                                        ?.selectedAddress
                                                    : null;
                                                if (cartCubit.state.cart !=
                                                        cart ||
                                                    cartCubit.storeHint !=
                                                        storeId ||
                                                    _method !=
                                                        preferredMethod ||
                                                    _instaPay != instaPay ||
                                                    _availability !=
                                                        storeCheck ||
                                                    (dineIn &&
                                                        _table != table) ||
                                                    _selectedOffer != offer ||
                                                    latestAddress != address ||
                                                    _notes.text != notes ||
                                                    _quote != quoted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                        content: Text(l.orders
                                                            .reviewedOrderChanged)),
                                                  );
                                                  return;
                                                }
                                                _submittedAddress = address;
                                                _submittedCart = cart;
                                                await cubit.submit(
                                                    cartCubit, cart, method,
                                                    addressId: address?.id,
                                                    table: table,
                                                    notes: notes,
                                                    reviewedDeliveryFee:
                                                        quote?.estimatedFee,
                                                    offer: offer,
                                                    paymentMethod: instaPay !=
                                                            null
                                                        ? PaymentMethod
                                                            .instaPay
                                                        : PaymentMethod.cash,
                                                    instaPayDestination:
                                                        instaPay);
                                              },
                                      ),
                                    )));
                          }),
                  body: AppContentWidth(
                      child: SafeArea(
                          child: RefreshIndicator(
                              onRefresh: _refresh,
                              child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: const EdgeInsets.all(AppSpacing.md),
                              children: [
                        if (checkout.busy ||
                            (available &&
                                _availability != null &&
                                storeStatus.connectionState !=
                                    ConnectionState.done))
                          const LinearProgressIndicator(),
                        if (available && blocked != null) ...[
                          Text(l.orders.failure(blocked)),
                          TextButton(
                            onPressed: checkout.busy
                                ? null
                                : () => setState(() {
                                      _availability =
                                          _checkStore(cubit, storeId);
                                    }),
                            child: Text(l.cart.retry),
                          ),
                        ],
                        if (checkout.checkHistory) ...[
                          Text(checkout.failure?.backendCode ==
                                  'instapay_unconfirmed'
                              ? l.orders.instaPayUnconfirmed
                              : l.orders.verifyHistory),
                          FilledButton(
                              onPressed: () => Navigator.pushReplacementNamed(
                                  context, AppRoutes.myOrders),
                              child: Text(l.orders.myOrders)),
                        ] else if (cart == null || cart.items.isEmpty)
                          Text(l.cart.emptyTitle)
                        else ...[
                          Text(l.orders.method,
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          CheckoutMethodsRow(
                              selected: method,
                              available: methods,
                              onSelected: checkout.busy || !storeVerified
                                  ? null
                                  : (method) => setState(() {
                                        _method = method;
                                        _table = null;
                                        if (method != CheckoutMethod.delivery &&
                                            _selectedOffer
                                                    ?.discountPercentage ==
                                                0) {
                                          _selectedOffer = null;
                                        }
                                      })),
                          if (storeVerified && method == null)
                            Text(CheckoutMethod.values
                                    .any((value) => value.isConfirmed)
                                ? l.orders.noFulfillment
                                : l.orders.pendingMethods),
                          const SizedBox(height: AppSpacing.md),
                          if (dineIn)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(l.orders.chooseTable,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium)),
                          if (dineIn && storeId == null)
                            Text(l.orders.unknownStore),
                          if (dineIn && storeId != null)
                            IgnorePointer(
                              ignoring: checkout.busy,
                              child: TablePicker(
                                  key: ValueKey((storeId, cart)),
                                  storeId: storeId,
                                  cart: cart,
                                  selected: _tableCart == cart ? _table : null,
                                  onSelected: (value) => setState(() {
                                        _table = value;
                                        _tableCart = cart;
                                      })),
                            ),
                          if (delivery)
                            IgnorePointer(
                                ignoring: checkout.busy,
                                child: const _CartAddressSection()),
                          const SizedBox(height: AppSpacing.md),
                          CartStoreBanner(storeId: storeId, cart: cart),
                          const SizedBox(height: AppSpacing.sm),
                          CheckoutOrderItems(cart: cart),
                          const SizedBox(height: AppSpacing.sm),
                          TrackingSurface(
                              child: TextField(
                            controller: _notes,
                            enabled: !checkout.busy,
                            minLines: 2,
                            maxLines: 4,
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.edit_note),
                              labelText: l.cart.additionalDetails,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(13)),
                            ),
                          )),
                          const SizedBox(height: AppSpacing.sm),
                          CheckoutPaymentSection(
                            destination: destination,
                            selected: instaPay,
                            onSelected: checkout.busy || !storeVerified
                                ? null
                                : (value) => setState(() => _instaPay = value),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          CheckoutOfferPicker(
                            key: ValueKey(storeId),
                            offers: _offers,
                            selected: offer,
                            delivery: delivery,
                            subTotal:
                                state.pricesAreStale ? null : cart.subTotal,
                            onSelected: checkout.busy
                                ? null
                                : (value) => setState(() {
                                      _selectedOffer = value;
                                    }),
                            onRefresh: checkout.busy || storeId == null
                                ? null
                                : () => setState(() {
                                      _selectedOffer = null;
                                      _offers = cubit.offersFor(storeId);
                                    }),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TrackingSurface(
                              child: CheckoutDeliveryQuote(
                            key: ValueKey(target),
                            quote: _quote,
                            cart: cart,
                            stale: state.pricesAreStale,
                            delivery: delivery,
                            dineIn: dineIn,
                            offer: offer,
                          )),
                          if (checkout.failure case final failure?)
                            Text(switch (failure.backendCode) {
                              'offer_unavailable' => l.offers.unavailable,
                              'outside_delivery_area' =>
                                l.catalog.storesOutsideDeliveryArea,
                              'delivery_quote_changed' => l.orders.ar
                                  ? 'رسوم التوصيل اتغيّرت. حدّث السعر قبل التأكيد.'
                                  : 'Delivery fees changed. Refresh the quote before confirming.',
                              'fulfillment_unavailable' =>
                                l.orders.fulfillmentUnavailable,
                              'instapay_unavailable' =>
                                l.orders.instaPayUnavailable,
                              _ => l.orders.failure(failure),
                            }),
                          if (checkout.failure?.backendCode ==
                                  'fulfillment_unavailable' ||
                              checkout.failure?.backendCode ==
                                  'instapay_unavailable')
                            TextButton(
                              onPressed: checkout.busy
                                  ? null
                                  : () => setState(() {
                                        _availability =
                                            _checkStore(cubit, storeId);
                                      }),
                              child: Text(l.cart.retry),
                            ),
                          if (checkout.failure?.backendCode == 'offer_unavailable')
                            TextButton(
                              onPressed: checkout.busy || storeId == null
                                  ? null
                                  : () => setState(() {
                                        _selectedOffer = null;
                                        _offers = cubit.offersFor(storeId);
                                      }),
                              child: Text(l.cart.retry),
                            ),
                          if (delivery && target != null && !checkout.busy)
                            TextButton(
                                onPressed: () => setState(() {
                                      _quote = cubit.quoteDelivery(
                                          target.$1, target.$2);
                                    }),
                                child: Text(l.cart.retry)),
                          if (state.isSynchronizationFailure || state.hasError)
                            TextButton(
                                onPressed: () => cartCubit.refresh(force: true),
                                child: Text(l.cart.retry)),
                        ],
                      ])))),
                )),
          );
        });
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
                    SizedBox(
                        width: 42,
                        height: 42,
                        child: Stack(alignment: Alignment.center, children: [
                          Icon(Icons.map_outlined,
                              color: colors.accent, size: 39),
                          Icon(Icons.location_on_rounded,
                              color: colors.link, size: 23),
                        ])),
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
