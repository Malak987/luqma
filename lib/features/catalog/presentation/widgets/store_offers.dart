import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/entities/menu_item.dart';
import '../../domain/queries/menu_item_filters.dart';
import '../cubit/store_menu_cubit.dart';
import '../cubit/store_menu_state.dart';
import 'menu_item_card.dart';
import '../../../../core/widgets/app_network_image.dart';

class StoreOffers extends StatelessWidget {
  const StoreOffers({required this.onOpenItem, required this.onViewAll, super.key});
  final ValueChanged<MenuItem> onOpenItem;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<StoreMenuCubit, StoreMenuState, (String, MenuItemFilters, bool)>(
      selector: (state) => (
        state.storeId, state.filters.withCategory(null).withSaleOnly(false),
        state.filters.saleOnly,
      ),
      builder: (context, scope) => scope.$3 ? const SizedBox.shrink() : _OffersContent(
        key: ValueKey(scope),
        storeId: scope.$1,
        filters: scope.$2,
        onOpenItem: onOpenItem,
        onViewAll: onViewAll,
      ),
    );
  }
}

class _OffersContent extends StatefulWidget {
  const _OffersContent({required this.storeId, required this.filters,
    required this.onOpenItem, required this.onViewAll, super.key});
  final String storeId;
  final MenuItemFilters filters;
  final ValueChanged<MenuItem> onOpenItem;
  final VoidCallback onViewAll;

  @override
  State<_OffersContent> createState() => _OffersContentState();
}

class _OffersContentState extends State<_OffersContent> {
  late Future<List<MenuItem>> _offers;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _offers = context.read<StoreMenuCubit>().loadOffers(widget.storeId, widget.filters, () => mounted);
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).catalog;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: FutureBuilder<List<MenuItem>>(
        future: _offers,
        builder: (context, snapshot) {
          final items = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done ||
              items == null || items.isEmpty) {
            return const SizedBox.shrink();
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(copy.offers, style: Theme.of(context).textTheme.titleMedium),
                  ),
                  TextButton(onPressed: widget.onViewAll, child: Text(copy.showAll)),
                ],
              ),
              SingleChildScrollView(scrollDirection: Axis.horizontal,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final item in items)
                    Padding(padding: const EdgeInsetsDirectional.only(end: 12),
                      child: _OfferTile(item: item, onTap: () => widget.onOpenItem(item))),
                ]),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OfferTile extends StatelessWidget {
  const _OfferTile({required this.item, required this.onTap});
  final MenuItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SizedBox(width: 140, child: InkWell(
      borderRadius: BorderRadius.circular(14), onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(borderRadius: BorderRadius.circular(14), child: Stack(children: [
          AspectRatio(aspectRatio: 1.3, child: AppNetworkImage(url: item.imageUrl,
              placeholder: const MenuArtworkPlaceholder())),
          PositionedDirectional(top: 6, start: 6, child: DecoratedBox(
            decoration: BoxDecoration(color: const Color(0xFF7B1E28), borderRadius: BorderRadius.circular(8)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              child: Text(l.catalog.discountPercent(item.discountPercent),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white))),
          )),
        ])),
        const SizedBox(height: 6),
        Text(l.locale.languageCode == 'ar' ? item.nameAr : item.nameEn,
            maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
        MenuItemPrice(item: item),
      ]),
    ));
  }
}
