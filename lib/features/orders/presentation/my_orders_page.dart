import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/app_localizations.dart';
import 'order_cubits.dart';
import 'order_details_page.dart';

class MyOrdersPage extends StatelessWidget {
  const MyOrdersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final copy = l.orders;
    final cubit = context.read<MyOrdersCubit>();
    return Scaffold(appBar: AppBar(title: Text(copy.myOrders)),
      body: SafeArea(child: BlocBuilder<MyOrdersCubit, MyOrdersState>(builder: (context, state) {
        return Column(children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButton<int>(isExpanded: true, value: state.status ?? -1,
              items: [
                DropdownMenuItem(value: -1, child: Text(copy.all)),
                for (var code = 0; code <= 6; code++)
                  DropdownMenuItem(value: code, child: Text(copy.statusLabel(code))),
              ],
              onChanged: (value) => cubit.reload(value == -1 ? null : value),
            ),
          ),
          Expanded(child: RefreshIndicator(onRefresh: () => cubit.reload(state.status),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16), itemCount: state.items.length + 1,
              itemBuilder: (context, index) {
                if (index < state.items.length) {
                  final order = state.items[index];
                  final name = (copy.ar ? order.storeNameAr : order.storeNameEn) ??
                      order.storeNameAr ?? order.storeNameEn;
                  return Card(child: ListTile(title: Text(name ?? copy.id(order.id)),
                    subtitle: Text([copy.statusLabel(order.status),
                      if (order.totalAmount != null) l.cart.amount(order.totalAmount!),
                    ].join(' · ')),
                    onTap: () => Navigator.push(context, MaterialPageRoute<void>(
                      builder: (_) => OrderDetailsPage(order),
                    )),
                  ));
                }
                if (state.busy) return const Center(child: CircularProgressIndicator());
                if (state.failure != null) return Column(children: [
                  Text(copy.failure(state.failure!)),
                  TextButton(onPressed: cubit.loadNext, child: Text(l.cart.retry)),
                ]);
                if (state.items.isEmpty) return Center(child: Text(copy.empty));
                if (state.hasNext) return OutlinedButton(onPressed: cubit.loadNext, child: Text(copy.more));
                return const SizedBox.shrink();
              },
            ),
          )),
        ]);
      })),
    );
  }
}
