import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../../core/localization/app_localizations.dart';
import '../../cart/domain/entities/cart.dart';
import '../domain/customer_order.dart';
import 'order_cubits.dart';

/// Keyed by the verified cart store so old results cannot become selectable.
class TablePicker extends StatefulWidget {
  const TablePicker(
      {required this.storeId,
      required this.cart,
      required this.selected,
      required this.onSelected,
      super.key});
  final String storeId;
  final Cart cart;
  final RestaurantTable? selected;
  final ValueChanged<RestaurantTable?> onSelected;
  @override
  State<TablePicker> createState() => _TablePickerState();
}

class _TablePickerState extends State<TablePicker> {
  late Future<List<RestaurantTable>> _request;
  int? _capacity;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _capacity = widget.selected?.capacity;
    _request = _loadTables();
  }

  Future<List<RestaurantTable>> _loadTables() async {
    final generation = ++_loadGeneration;
    final storeId = widget.storeId;
    final cart = widget.cart;
    final tables =
        await context.read<CheckoutCubit>().loadTables(storeId, cart);
    final unique = <String, RestaurantTable>{};
    for (final table in tables) {
      if (table.storeId.toLowerCase() == storeId.toLowerCase()) {
        unique.putIfAbsent(table.id.toLowerCase(), () => table);
      }
    }
    if (mounted &&
        generation == _loadGeneration &&
        identical(widget.cart, cart) &&
        widget.storeId == storeId) {
      final selected = widget.selected;
      if (selected != null && !unique.containsKey(selected.id.toLowerCase())) {
        widget.onSelected(null);
      }
    }
    return unique.values.toList(growable: false);
  }

  void _refresh() => setState(() => _request = _loadTables());

  void _selectCapacity(int? capacity) {
    final selected = widget.selected;
    if (selected != null && capacity != null && selected.capacity != capacity) {
      widget.onSelected(null);
    }
    setState(() => _capacity = capacity);
  }

  void _selectTable(RestaurantTable table) {
    widget.onSelected(table);
    setState(() => _capacity = table.capacity);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<List<RestaurantTable>>(
        future: _request,
        builder: (context, result) {
          if (result.connectionState != ConnectionState.done)
            return const LinearProgressIndicator();
          final tables = result.data ?? const <RestaurantTable>[];
          final capacities = {
            for (final table in tables)
              if ((table.capacity ?? 0) > 0) table.capacity!,
          }.toList()
            ..sort();
          final capacity = capacities.contains(_capacity) ? _capacity : null;
          final visible = tables
              .where((table) => capacity == null || table.capacity == capacity);
          final error = result.error;
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (result.hasError)
                  Text(l.orders.failure(
                    error is FailureException
                        ? error.failure
                        : const Failure(FailureCode.unknown),
                  ))
                else if (tables.isEmpty)
                  Text(l.orders.noTables)
                else ...[
                  if (capacities.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final value in <int?>[null, ...capacities])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ChoiceChip(
                              label: Text(value == null
                                  ? l.orders.all
                                  : l.orders.seats(value)),
                              selected: capacity == value,
                              onSelected: (_) => _selectCapacity(value),
                            ),
                          ),
                      ]),
                    ),
                  const SizedBox(height: 8),
                  LayoutBuilder(builder: (context, constraints) {
                    final scaled =
                        MediaQuery.textScalerOf(context).scale(14) / 14;
                    final columns = (constraints.maxWidth / (138 * scaled))
                        .floor()
                        .clamp(1, 4)
                        .toInt();
                    final width =
                        (constraints.maxWidth - 10 * (columns - 1)) / columns;
                    return Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final table in visible)
                        SizedBox(
                            width: width,
                            child: _TableCard(
                                table: table,
                                selected: table.id == widget.selected?.id,
                                onTap: () => _selectTable(table))),
                    ]);
                  }),
                ],
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .refreshIndicatorSemanticLabel,
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                    )),
              ]);
        });
  }
}

class _TableCard extends StatelessWidget {
  const _TableCard(
      {required this.table, required this.selected, required this.onTap});
  final RestaurantTable table;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).orders;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.onPrimary : scheme.onSurface;
    final border = selected ? scheme.primary : scheme.outlineVariant;
    return Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? scheme.primary : scheme.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: border, width: selected ? 2 : 1)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Icon(
                          selected
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 18,
                          color: color)),
                  SizedBox(
                      width: 74,
                      height: 44,
                      child:
                          TableSeating(capacity: table.capacity, color: color)),
                  const SizedBox(height: 6),
                  Text(table.name ?? table.id,
                      textAlign: TextAlign.center,
                      style:
                          theme.textTheme.titleSmall?.copyWith(color: color)),
                  if (table.capacity != null)
                    Text(copy.seats(table.capacity!),
                        style:
                            theme.textTheme.bodySmall?.copyWith(color: color)),
                ]),
              )),
        ));
  }
}

class TableSeating extends StatelessWidget {
  const TableSeating({required this.capacity, required this.color, super.key});
  final int? capacity;
  final Color color;

  @override
  Widget build(BuildContext context) => capacity == null || capacity! < 1
      ? Icon(Icons.table_restaurant_outlined, color: color)
      : CustomPaint(painter: _SeatingPainter(capacity!, color));
}

/// The owner dashboard uses chairs, a single booth, opposing booths and a
/// banquet table for the four capacity tiers.
class _SeatingPainter extends CustomPainter {
  const _SeatingPainter(this.capacity, this.color);
  final int capacity;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 90, size.height / 52);
    void shape(double x, double y, double w, double h, double radius) {
      final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h), Radius.circular(radius));
      canvas.drawRRect(rect, Paint()..color = color.withValues(alpha: .15));
      canvas.drawRRect(
          rect,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }

    if (capacity <= 2) {
      shape(32, 13, 26, 26, 13);
      shape(23, 18, 5, 16, 3);
      if (capacity == 2) shape(62, 18, 5, 16, 3);
      return;
    }
    final width = capacity > 6 ? 58.0 : 44.0;
    final left = (90 - width) / 2;
    shape(left, 16, width, 20, 6);
    shape(left, 4, width, 7, 4);
    if (capacity <= 4) {
      shape(left, 41, 16, 6, 3);
      shape(left + 28, 41, 16, 6, 3);
    } else {
      shape(left, 41, width, 7, 4);
    }
    if (capacity > 6) {
      shape(6, 19, 5, 14, 3);
      shape(79, 19, 5, 14, 3);
    }
  }

  @override
  bool shouldRepaint(_SeatingPainter old) =>
      old.color != color || old.capacity != capacity;
}
