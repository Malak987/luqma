import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/features/cart/domain/entities/cart.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';
import 'package:luqma_app/features/orders/presentation/order_cubits.dart';
import 'package:luqma_app/features/orders/presentation/table_picker.dart';

class _OrderRepository extends Fake implements OrderRepository {}

class _Tables extends Fake implements GetStoreTablesUseCase {
  @override
  Future<List<RestaurantTable>> call(String storeId, Cart cart) async => const [
        RestaurantTable(
            id: 'four', storeId: 'store', name: 'Four', capacity: 4),
        RestaurantTable(id: 'two', storeId: 'store', name: 'Two', capacity: 2),
        RestaurantTable(
            id: 'TWO', storeId: 'store', name: 'Duplicate', capacity: 2),
        RestaurantTable(
            id: 'other', storeId: 'other', name: 'Other store', capacity: 3),
      ];
}

void main() {
  testWidgets('filters actual capacity groups and clears a mismatched table',
      (tester) async {
    final cubit =
        CheckoutCubit(PlaceOrderUseCase(_OrderRepository()), _Tables());
    addTearDown(cubit.close);
    final cart = Cart(items: [], totalQuantity: 0, subTotal: 0);
    RestaurantTable? selected;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: BlocProvider.value(
          value: cubit,
          child: Scaffold(
            body: StatefulBuilder(
                builder: (context, update) => TablePicker(
                      storeId: 'store',
                      cart: cart,
                      selected: selected,
                      onSelected: (table) => update(() => selected = table),
                    )),
          )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Duplicate'), findsNothing);
    expect(find.text('Other store'), findsNothing);
    final chips =
        tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).toList();
    expect(chips, hasLength(3));
    expect((chips[1].label as Text).data, contains('2'));
    expect((chips[2].label as Text).data, contains('4'));
    await tester.tap(find.text('Four'));
    await tester.pumpAndSettle();
    expect(selected?.id, 'four');
    await tester.tap(find.byType(ChoiceChip).at(1));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('Four'), findsNothing);
    expect(find.text('Two'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
