import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/features/cart/domain/entities/cart_line.dart';
import 'package:luqma_app/features/cart/presentation/cubit/cart_state.dart';
import 'package:luqma_app/features/cart/presentation/pages/cart_page.dart';
import 'package:luqma_app/features/cart/presentation/widgets/checkout_confirmation_dialog.dart';
import 'package:luqma_app/features/cart/presentation/widgets/checkout_review_sections.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';
import 'package:luqma_app/features/cart/presentation/cubit/cart_cubit.dart';

import '../support/cart_fixtures.dart';
import '../../../support/responsive_sweep.dart';

void main() {
  final lines = <CartLine>[
    cartLine(
      quantity: 99,
      addons: const <CartLineAddon>[],
    ),
    cartLine(id: 'b', menuItemOptionId: null, quantity: 1, available: false),
  ];

  responsiveSweep('cart populated', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: Scaffold(
        body: CartPageContent(
          state:
              CartState(status: CartStatus.populated, cart: cart(items: lines)),
          onRetry: () async {},
          onClearCart: () async => CartMutationResult.success,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
  });

  for (final status in [CartStatus.empty, CartStatus.error]) {
    responsiveSweep('cart $status', (tester, locale, scale) async {
      await tester.pumpWidget(sweepApp(
        locale: locale,
        scale: scale,
        home: Scaffold(
          body: CartPageContent(
            state: CartState(status: status),
            onRetry: () async {},
            onBrowseRestaurants: () {},
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));
    });
  }

  responsiveSweep('checkout sections', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: Scaffold(
        body: ListView(padding: const EdgeInsets.all(16), children: [
          CheckoutMethodsRow(
              selected: CheckoutMethod.delivery, onSelected: (_) {}),
          CheckoutOrderItems(cart: cart(items: lines)),
        ]),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
  });

  responsiveSweep('checkout confirmation dialog',
      (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<bool>(
              context: context,
              builder: (_) => const CheckoutConfirmationDialog(),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  });
}
