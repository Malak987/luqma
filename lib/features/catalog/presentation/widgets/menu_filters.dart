import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../domain/queries/store_filters.dart';
import '../cubit/store_menu_cubit.dart';
import '../cubit/store_menu_state.dart';
import 'price_range_sheet.dart';

class MenuProductFilters extends StatefulWidget {
  const MenuProductFilters({super.key});
  @override
  State<MenuProductFilters> createState() => _MenuProductFiltersState();
}

class _MenuProductFiltersState extends State<MenuProductFilters> {
  late final TextEditingController _search;
  Timer? _debounce;
  bool _loadingPrices = false;
  bool _priceFailed = false;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(
      text: context.read<StoreMenuCubit>().state.filters.search ?? '',
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _submitSearch(String text) {
    _debounce?.cancel();
    unawaited(context.read<StoreMenuCubit>().search(text));
  }

  void _searchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _submitSearch(text);
    });
  }

  Future<void> _choosePrice() async {
    if (_loadingPrices) return;
    final cubit = context.read<StoreMenuCubit>();
    final storeId = cubit.state.storeId;
    setState(() {
      _loadingPrices = true;
      _priceFailed = false;
    });
    num? ceiling;
    try {
      ceiling = await cubit.loadMenuPriceCeiling(() => mounted);
    } catch (_) {
      // A partially loaded menu cannot establish its maximum price.
    }
    if (!mounted) return;
    setState(() => _loadingPrices = false);
    if (cubit.state.storeId != storeId) return;
    if (ceiling == null || ceiling < PriceRangeSheet.minimum) {
      setState(() => _priceFailed = true);
      return;
    }
    final current = cubit.state.filters;
    final range = await PriceRangeSheet.show(
      context,
      ceiling: ceiling,
      initial: current.maxPrice == null
          ? null
          : StorePriceRange(
              min: PriceRangeSheet.minimum,
              max: current.maxPrice!,
            ),
    );
    if (mounted && !cubit.isClosed && cubit.state.storeId == storeId && range != null) {
      await cubit.setPriceRange(range.min, range.max);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).catalog;
    final cubit = context.read<StoreMenuCubit>();
    return BlocConsumer<StoreMenuCubit, StoreMenuState>(
      listenWhen: (before, after) => before.storeId != after.storeId ||
          before.filters.search != after.filters.search,
      listener: (context, state) {
        final text = state.filters.search ?? '';
        if (_search.text.trim() == text) return;
        _debounce?.cancel();
        _search.text = text;
      },
      buildWhen: (before, after) => before.filters != after.filters,
      builder: (context, state) {
        final filters = state.filters;
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppTextField(
              key: const Key('menu_search'),
              controller: _search,
              hintText: copy.searchProducts,
              semanticLabel: copy.searchProducts,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                key: const Key('menu_search_clear'),
                tooltip: copy.clearSearch,
                onPressed: () {
                  _search.clear();
                  _submitSearch('');
                },
                icon: const Icon(Icons.close),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _searchChanged,
              onSubmitted: _submitSearch,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              key: const Key('menu_price_range'),
              leading: const Icon(Icons.payments_outlined),
              title: Text(copy.priceRange),
              subtitle: Text(filters.maxPrice == null
                  ? copy.anyPrice
                  : copy.priceRangeText(PriceRangeSheet.minimum, filters.maxPrice!)),
              onTap: _loadingPrices ? null : _choosePrice,
              trailing: filters.maxPrice == null ? null : IconButton(
                tooltip: copy.clearFilters,
                icon: const Icon(Icons.close),
                onPressed: () => cubit.setPriceRange(null, null),
              ),
            ),
            if (_loadingPrices) const LinearProgressIndicator(),
            if (_priceFailed) Text(copy.priceRangeUnavailable),
            SwitchListTile.adaptive(
              key: const Key('menu_sale_only'),
              contentPadding: EdgeInsets.zero,
              value: filters.saleOnly,
              title: Text(copy.saleOnly),
              onChanged: cubit.setSaleOnly,
            ),
          ]),
        );
      },
    );
  }
}

class MenuFiltersSheet extends StatelessWidget {
  const MenuFiltersSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).catalog;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Text(copy.productFilters, style: Theme.of(context).textTheme.titleLarge),
              ),
              const MenuProductFilters(),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
                child: AppButton(
                  key: const Key('menu_filters_done'),
                  text: copy.done,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
