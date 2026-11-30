import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../cubit/cart_cubit.dart';
import '../cubit/cart_state.dart';
import '../widgets/cart_checkout_panel.dart';
import '../../../address/domain/entities/address.dart';
import '../../../address/presentation/cubit/address_setup_cubit.dart';
import '../../../address/presentation/cubit/address_setup_state.dart';
import '../../../address/presentation/widgets/address_manager_sheet.dart';

class CheckoutReviewPage extends StatelessWidget {
  const CheckoutReviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final copy = l10n.cart;
    return Scaffold(
      appBar: AppBar(title: Text(copy.checkout)),
      body: SafeArea(child: BlocBuilder<CartCubit, CartState>(
        builder: (context, state) {
          final cart = state.cart;
          if (cart == null || cart.items.isEmpty) {
            return Center(child: Text(copy.emptyTitle));
          }
          return ListView(padding: const EdgeInsets.all(AppSpacing.md), children: [
            const _CartAddressSection(),
            const SizedBox(height: AppSpacing.md),
            Text(copy.orderSummary, style: Theme.of(context).textTheme.titleLarge),
            for (final line in cart.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(line.nameFor(l10n.locale.languageCode == 'ar')),
                subtitle: Text([
                  if (line.optionNameFor(l10n.locale.languageCode == 'ar')?.isNotEmpty == true)
                    line.optionNameFor(l10n.locale.languageCode == 'ar')!,
                  ...line.addons.map((addon) => addon.nameFor(l10n.locale.languageCode == 'ar')),
                  copy.itemsInCart(line.quantity),
                ].join(' · ')),
                trailing: Text(copy.amount(line.lineTotal)),
              ),
            TextField(maxLines: 2, textInputAction: TextInputAction.done,
                decoration: InputDecoration(labelText: copy.additionalDetails,
                    border: const OutlineInputBorder())),
            const SizedBox(height: AppSpacing.md),
            CartPriceBreakdown(subTotal: cart.subTotal, stale: state.pricesAreStale),
            const Divider(),
            ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.payments_outlined),
                title: Text(copy.payment), subtitle: Text(copy.paymentPending)),
            Text(copy.checkoutUnavailable, textAlign: TextAlign.center),
          ]);
        },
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
            : [address.title, address.district, address.city]
                .where((s) => s.trim().isNotEmpty)
                .join('، ');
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
