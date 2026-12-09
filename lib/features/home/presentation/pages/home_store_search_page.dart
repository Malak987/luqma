import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../address/presentation/cubit/address_setup_cubit.dart';
import '../../../address/presentation/cubit/address_setup_state.dart';
import '../../../catalog/presentation/utils/delivery_store_origin.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_section_feedback.dart';
import '../../../catalog/domain/repositories/store_route_distance.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/routing/catalog_route_arguments.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../../catalog/domain/queries/store_filters.dart';
import '../../../catalog/presentation/widgets/price_range_sheet.dart';
import '../../../catalog/presentation/widgets/store_card.dart';
import '../cubit/home_cubit.dart';

class HomeStoreSearchPage extends StatefulWidget {
  const HomeStoreSearchPage({required this.home, required this.query, super.key});
  final HomeCubit home;
  final String query;

  @override
  State<HomeStoreSearchPage> createState() => _HomeStoreSearchPageState();
}

class _HomeStoreSearchPageState extends State<HomeStoreSearchPage> {
  late final TextEditingController _controller;
  late Future<List<Store>> _results;
  StorePriceRange? _price;
  int _generation = 0;
  late String _query;
  StreamSubscription<AddressSetupState>? _addressSubscription;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.query);
    _search(widget.query);
    final addresses = context.read<AddressSetupCubit?>();
    if (addresses != null) {
      var origin = addresses.state.selectedAddress.storeOrigin;
      _addressSubscription = addresses.stream.listen((state) {
        final updated = state.selectedAddress.storeOrigin;
        if (updated == origin || !mounted) return;
        origin = updated;
        widget.home.setDeliveryOrigin(origin);
        setState(() {
          _price = null;
          _search(_query);
        });
      });
    }
  }

  void _search(String text) {
    _query = text;
    final generation = ++_generation;
    _results = widget.home.searchStores(text, () => mounted && generation == _generation);
  }

  Future<void> _choosePrice(List<Store> results) async {
    num ceiling = 0;
    for (final store in results) {
      final price = store.priceTo ?? store.priceFrom;
      if (price != null && price.isFinite && price > ceiling) ceiling = price;
    }
    if (ceiling < PriceRangeSheet.minimum) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context).catalog.priceRangeUnavailable),
      ));
      return;
    }
    final generation = _generation;
    final price = await PriceRangeSheet.show(context, ceiling: ceiling, initial: _price);
    if (mounted && generation == _generation && price != null) {
      setState(() => _price = price);
    }
  }

  @override
  void dispose() {
    _generation++;
    _addressSubscription?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).catalog;
    return Scaffold(
      appBar: AppBar(title: TextField(
        controller: _controller,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: copy.searchStores),
        onSubmitted: (text) {
          if (text.trim().isEmpty) return;
          setState(() {
            _price = null;
            _search(text.trim());
          });
        },
      )),
      body: FutureBuilder<List<Store>>(
        future: _results,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return Center(child: AppSectionFeedback(
              icon: Icons.cloud_off_outlined,
              message: error is FailureException && error.failure is StoreRouteFailure
                  ? copy.storeRoutesUnavailable
                  : copy.storesFailed,
              action: TextButton(
                onPressed: () => setState(() => _search(_query)),
                child: Text(copy.retry),
              ),
            ));
          }
          final results = snapshot.data ?? const <Store>[];
          final price = _price;
          final visible = price == null ? results : results.where(
              (store) => store.matchesPriceRange(price.min, price.max)).toList();
          return Column(children: [
            if (results.isNotEmpty)
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (price != null)
                  TextButton(onPressed: () => setState(() => _price = null),
                      child: Text(copy.clearFilters)),
                IconButton(tooltip: copy.priceRange, icon: const Icon(Icons.tune_rounded),
                    onPressed: () => _choosePrice(results)),
              ]),
            Expanded(
              child: visible.isEmpty
                  ? RefreshIndicator(
                      onRefresh: () async {
                        setState(() => _search(_query));
                      },
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 120),
                          Center(child: Text(copy.noSearchResults)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        setState(() => _search(_query));
                      },
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final store = visible[index];
                          return StoreCard(
                              store: store,
                              onTap: () {
                                AppRouter.pushNamed<void>(
                                    context, AppRoutes.storeDetails,
                                    arguments:
                                        StoreDetailsArguments(store: store));
                              });
                        },
                      ),
                    ),
            ),
          ]);
        },
      ),
    );
  }
}
