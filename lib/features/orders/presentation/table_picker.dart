import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../../core/localization/app_localizations.dart';
import '../../cart/domain/entities/cart.dart';
import '../domain/customer_order.dart';
import 'order_cubits.dart';

/// Keyed by the verified cart store so old results cannot become selectable.
class TablePicker extends StatefulWidget {
  const TablePicker({required this.storeId, required this.cart, required this.selected,
      required this.onSelected, super.key});
  final String storeId;
  final Cart cart;
  final RestaurantTable? selected;
  final ValueChanged<RestaurantTable?> onSelected;
  @override
  State<TablePicker> createState() => _TablePickerState();
}

class _TablePickerState extends State<TablePicker> {
  late Future<List<RestaurantTable>> _request;

  @override
  void initState() {
    super.initState();
    _request = context.read<CheckoutCubit>().loadTables(widget.storeId, widget.cart);
  }

  void _refresh() {
    widget.onSelected(null);
    setState(() => _request = context.read<CheckoutCubit>().loadTables(widget.storeId, widget.cart));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<List<RestaurantTable>>(future: _request, builder: (context, result) {
      if (result.connectionState != ConnectionState.done) return const LinearProgressIndicator();
      final tables = result.data ?? const <RestaurantTable>[];
      final error = result.error;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (result.hasError) Text(l.orders.failure(
          error is FailureException ? error.failure : const Failure(FailureCode.unknown),
        )) else if (tables.isEmpty) Text(l.orders.noTables)
        else DropdownButton<String>(
          isExpanded: true,
          hint: Text(l.orders.table),
          value: tables.any((t) => t.id == widget.selected?.id) ? widget.selected?.id : null,
          items: [for (final table in tables) DropdownMenuItem(
            value: table.id, child: Text([
              table.name ?? table.id,
              if (table.capacity != null) l.orders.seats(table.capacity!),
            ].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
          )],
          onChanged: (id) => widget.onSelected(tables.where((t) => t.id == id).firstOrNull),
        ),
        Align(alignment: AlignmentDirectional.centerEnd, child: IconButton(
          tooltip: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
          onPressed: _refresh, icon: const Icon(Icons.refresh),
        )),
      ]);
    });
  }
}
