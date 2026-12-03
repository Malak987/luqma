import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../../catalog/domain/usecases/get_store_details_use_case.dart';
import '../../../orders/domain/order_repository.dart';
import '../../domain/entities/cart.dart';

class CartStoreBanner extends StatefulWidget {
  const CartStoreBanner({required this.storeId, required this.cart, super.key});
  final String? storeId;
  final Cart cart;

  @override
  State<CartStoreBanner> createState() => _CartStoreBannerState();
}

class _CartStoreBannerState extends State<CartStoreBanner> {
  late Future<Store?> _store = _resolve();
  Set<String> _ids(Cart cart) => cart.items.map((line) => line.menuItemId).toSet();

  @override
  void didUpdateWidget(CartStoreBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = _ids(oldWidget.cart);
    final next = _ids(widget.cart);
    if (widget.storeId != oldWidget.storeId || ids.length != next.length ||
        !ids.containsAll(next)) {
      _store = _resolve();
    }
  }

  Future<Store?> _resolve() async {
    final id = widget.storeId;
    if (id == null) return null;
    await sl<GetStoreTablesUseCase>().verifyCartStore(id, widget.cart);
    return (await sl<GetStoreDetailsUseCase>()(id)).store;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<Store?>(future: _store, builder: (context, result) {
      final store = result.connectionState == ConnectionState.done ? result.data : null;
      final cuisines = store?.cuisines.map((c) => c.localizedName(l.orders.ar))
          .whereType<String>().where((text) => text.isNotEmpty).take(3).join(' · ');
      return ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: ColoredBox(color: const Color(0xff7b1e28), child: Stack(children: [
          if (store?.coverImageUrl != null)
            PositionedDirectional(end: 0, top: 0, bottom: 0, width: 136,
              child: ShaderMask(
                shaderCallback: (bounds) => LinearGradient(
                  begin: AlignmentDirectional.centerStart.resolve(Directionality.of(context)),
                  end: AlignmentDirectional.centerEnd.resolve(Directionality.of(context)),
                  colors: const [Colors.transparent, Colors.white],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: AppNetworkImage(url: store!.coverImageUrl,
                    placeholder: const SizedBox.shrink()),
              )),
          Padding(padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 64, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Image.asset(l.orders.ar ? 'assets/brand/luqma_dark.png' :
                  'assets/brand/luqma_en_cream.png', height: 38, width: 84,
                  alignment: AlignmentDirectional.centerStart, semanticLabel: l.orders.ar ? 'لقمة' : 'Luqma'),
              if (store != null)
                Text(l.orders.ar ? store.nameAr : store.nameEn,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white)),
              if (cuisines != null && cuisines.isNotEmpty)
                Text(cuisines, style: const TextStyle(color: Colors.white)),
            ])),
        ])),
      );
    });
  }
}
