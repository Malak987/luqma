import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/payments/insta_pay_destination.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/cart/domain/usecases/add_to_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/clear_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/get_my_cart_use_case.dart';
import 'package:luqma_app/features/cart/domain/usecases/update_to_cart_use_case.dart';
import 'package:luqma_app/features/cart/presentation/cubit/cart_cubit.dart';
import 'package:luqma_app/features/cart/presentation/pages/checkout_review_page.dart';
import 'package:luqma_app/features/cart/presentation/widgets/checkout_review_sections.dart';
import 'package:luqma_app/features/catalog/domain/entities/store.dart';
import 'package:luqma_app/features/catalog/domain/repositories/store_details_repository.dart';
import 'package:luqma_app/features/catalog/domain/usecases/ensure_store_open_use_case.dart';
import 'package:luqma_app/features/catalog/domain/usecases/get_store_details_use_case.dart';
import 'package:luqma_app/features/orders/domain/customer_order.dart';
import 'package:luqma_app/features/orders/domain/insta_pay_payment.dart';
import 'package:luqma_app/features/orders/domain/order_repository.dart';
import 'package:luqma_app/features/orders/domain/payment_method.dart';
import 'package:luqma_app/features/account/domain/entities/user_profile.dart';
import 'package:luqma_app/features/orders/presentation/insta_pay_eligibility.dart';
import 'package:luqma_app/features/orders/presentation/insta_pay_payment_panel.dart';
import 'package:luqma_app/features/orders/presentation/order_cubits.dart';
import 'package:luqma_app/features/orders/presentation/order_details_page.dart';
import 'package:url_launcher/url_launcher.dart';

import '../cart/support/cart_fixtures.dart';

const _storeId = '30000000-abcd-4000-8000-000000000001';
const _instaPayChoice = Key('checkout_payment_instapay');
const _openLink = Key('instapay_open');
const _copyAmount = Key('instapay_copy_amount');
const _copyRecipient = Key('instapay_copy_recipient');
const _recipientNumber = '01200000001';

Widget _localizedApp({
  required Locale locale,
  required double scale,
  required Widget home,
}) =>
    MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    );

class _Orders extends Fake implements OrderRepository {
  CustomerOrder? current;
  int reads = 0;

  @override
  Future<OrdersPage> myOrders({required int pageNumber, int? status}) async {
    reads++;
    return OrdersPage([if (current case final order?) order], pageNumber, false);
  }
}

class _Tables extends Fake implements GetStoreTablesUseCase {}

class _Details extends Fake implements StoreDetailsRepository {
  _Details(this.store);
  final Store store;

  @override
  Future<StoreDetailsSnapshot> get(String id,
          {StoreDetailsLocation? location, bool force = false}) async =>
      StoreDetailsSnapshot(store, DateTime.utc(2026));
}

void main() {
  setUp(() => profileLoaderForTest = () async => const UserProfile(
      id: 'test-customer',
      name: 'Test',
      email: 'test@example.test',
      phoneNumber: '01000000000',
      address: '',
      role: 'Customer',
      emailConfirmed: true,
      phoneNumberConfirmed: true,
      isArchived: false));
  tearDown(() => profileLoaderForTest = null);

  for (final locale in [const Locale('ar'), const Locale('en')]) {
    final copy = AppLocalizations(locale).orders;
    final handle =
        locale.languageCode == 'ar' ? 'test_diner_ar' : 'test_diner_en';
    final payee = InstaPayDestination.tryParse(
        'https://ipn.eg/S/$handle/instapay/Test123')!;
    final manualPayee = InstaPayDestination.tryParse(null,
        recipient: _recipientNumber, recipientName: 'Test recipient')!;
    final storeName =
        locale.languageCode == 'ar' ? 'مطعم تجريبي' : 'Test Diner';

    testWidgets('new order copies its exact total and opens InstaPay once $locale',
        (tester) async {
      final events = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          events.add(call.arguments['text']);
        }
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));

      Widget paymentPanel({required bool canPay}) => _localizedApp(
            locale: locale,
            scale: 1,
            home: Scaffold(
              body: InstaPayPaymentPanel(
                storeName: storeName,
                payment: InstaPayPayment(
                  storeId: _storeId,
                  destination: payee,
                  amountMinor: 12550,
                ),
                canPay: canPay,
                autoOpen: true,
                launch: (uri, {mode = LaunchMode.platformDefault}) async {
                  events.add((uri, mode));
                  return true;
                },
              ),
            ),
          );

      await tester.pumpWidget(paymentPanel(canPay: true));
      await tester.pumpAndSettle();
      expect(events, ['125.50', (payee.link, LaunchMode.externalNonBrowserApplication)]);
      expect(find.text(copy.instaPayPending), findsOneWidget);
      // Rebuilding while still payable must not auto-open again.
      await tester.pumpWidget(paymentPanel(canPay: true));
      await tester.pumpAndSettle();
      expect(events, hasLength(2));
      // Once no longer payable, actions are hidden and no success confirmation is shown.
      await tester.pumpWidget(paymentPanel(canPay: false));
      await tester.pumpAndSettle();
      expect(find.text(copy.instaPayPending), findsNothing);
      expect(find.text(copy.instaPayVerified), findsNothing);
      expect(find.byKey(_openLink), findsNothing);
      expect(events, hasLength(2));
    });

    testWidgets('clipboard errors still allow the official link to open $locale',
        (tester) async {
      final modes = <LaunchMode>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'clipboard_unavailable');
        }
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.pumpWidget(_localizedApp(
        locale: locale,
        scale: 1,
        home: Scaffold(
          body: InstaPayPaymentPanel(
            storeName: null,
            payment: InstaPayPayment(
              storeId: _storeId,
              destination: payee,
              amountMinor: 12550,
            ),
            canPay: true,
            autoOpen: true,
            launch: (uri, {mode = LaunchMode.platformDefault}) async {
              expect(uri, payee.link);
              modes.add(mode);
              if (mode == LaunchMode.externalNonBrowserApplication) {
                throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
              }
              return true;
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(modes, [
        LaunchMode.externalNonBrowserApplication,
        LaunchMode.externalApplication,
      ]);
      expect(find.text(copy.instaPayPending), findsOneWidget);
      expect(find.text(copy.instaPayVerified), findsNothing);
    });

    testWidgets('returning to the order refreshes data without confirming payment $locale',
        (tester) async {
      CustomerOrder order({required int orderStatus}) =>
          CustomerOrder(
            id: 'instapay-review-order',
            userId: 'test-customer',
            storeId: _storeId,
            orderType: 0,
            status: orderStatus,
            paymentMethod: PaymentMethod.instaPay,
            totalAmount: 125.50,
            instaPayNumber: '$handle@instapay',
            instaPayName: 'Test recipient',
            instaPayPaymentLink: payee.link.toString(),
            items: const [],
          );
      final orders = _Orders()..current = order(orderStatus: 1);
      sl.registerSingleton(GetMyOrdersUseCase(orders));
      addTearDown(() => sl.unregister<GetMyOrdersUseCase>());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(_localizedApp(
        locale: locale,
        scale: 1,
        home: OrderDetailsPage(order(orderStatus: 0), openInstaPayOnArrival: false),
      ));
      await tester.pumpAndSettle();
      expect(find.text(copy.instaPayPending), findsOneWidget);
      expect(orders.reads, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(orders.reads, 1);
      expect(find.text(copy.instaPayVerified), findsNothing);
      expect(find.text(copy.instaPayPending), findsNothing);
      expect(find.byKey(_openLink), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
        'copies the exact amount and remains pending after returning $locale',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final launches = <(Uri, LaunchMode)>[];
      String? clipboard;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = call.arguments['text'] as String?;
        }
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.pumpWidget(_localizedApp(
        locale: locale,
        scale: 2,
        home: Scaffold(
            body: SingleChildScrollView(
                child: InstaPayPaymentPanel(
          storeName: storeName,
          payment: InstaPayPayment(
              storeId: _storeId,
              destination: payee,
              amountMinor: 12550),
          canPay: true,
          launch: (uri, {mode = LaunchMode.platformDefault}) async {
            launches.add((uri, mode));
            return true;
          },
        ))),
      ));
      expect(find.text(storeName), findsOneWidget);
      expect(
          find.text(copy.instaPayRecipient(payee.recipient)), findsOneWidget);
      expect(find.text(copy.instaPayAmount('125.50')), findsOneWidget);
      expect(launches, isEmpty);
      await tester.ensureVisible(find.byKey(_copyAmount));
      await tester.tap(find.byKey(_copyAmount).hitTestable());
      await tester.pumpAndSettle();
      expect(clipboard, '125.50');
      // On a short viewport the copy confirmation can cover the lower button.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(_openLink));
      await tester.pump();
      await tester.tap(find.byKey(_openLink).hitTestable());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(launches, [(payee.link, LaunchMode.externalNonBrowserApplication)]);
      expect(find.text(copy.instaPayPending), findsOneWidget);
      expect(find.text(copy.instaPayVerified), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'failed launch is retryable without changing payment status $locale',
        (tester) async {
      var attempts = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.pumpWidget(_localizedApp(
        locale: locale,
        scale: 1,
        home: Scaffold(
            body: InstaPayPaymentPanel(
          storeName: storeName,
          payment: InstaPayPayment(
              storeId: _storeId,
              destination: payee,
              amountMinor: 12550),
          canPay: true,
          launch: (uri, {mode = LaunchMode.platformDefault}) async {
            attempts++;
            if (attempts == 2) throw PlatformException(code: 'unavailable');
            return false;
          },
        )),
      ));
      for (var attempt = 0; attempt < 2; attempt++) {
        await tester.tap(find.byKey(_openLink));
        await tester.pumpAndSettle();
        expect(find.text(copy.instaPayOpenFailed), findsOneWidget);
        expect(find.text(copy.instaPayPending), findsOneWidget);
        expect(find.text(copy.instaPayVerified), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      }
      expect(attempts, 6);
    });

    testWidgets('manual payment copies the recipient without a link in $locale',
        (tester) async {
      String? clipboard;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = call.arguments['text'] as String?;
        }
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.pumpWidget(_localizedApp(
        locale: locale,
        scale: 1,
        home: Scaffold(
          body: InstaPayPaymentPanel(
            storeName: storeName,
            payment: InstaPayPayment(
                storeId: _storeId,
                destination: manualPayee,
                amountMinor: 12550),
            canPay: true,
          ),
        ),
      ));
      expect(find.text(copy.instaPayRecipientName('Test recipient')),
          findsOneWidget);
      expect(find.text(copy.instaPayManualTransfer), findsOneWidget);
      expect(find.byKey(_openLink), findsNothing);
      await tester.tap(find.byKey(_copyRecipient));
      await tester.pumpAndSettle();
      expect(clipboard, _recipientNumber);
      expect(find.text(copy.instaPayPending), findsOneWidget);
    });

    for (final destination in [null, payee, manualPayee]) {
      testWidgets(
          'checkout respects store choices $locale InstaPay=${destination?.recipient}',
          (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final repository = FakeCartRepository()
          ..currentCart = cart(items: [cartLine()]);
        final basket = CartCubit(
          addToCartUseCase: AddToCartUseCase(repository),
          updateToCartUseCase: UpdateToCartUseCase(repository),
          clearCartUseCase: ClearCartUseCase(repository),
          getMyCartUseCase: GetMyCartUseCase(repository),
        )..rememberStore(_storeId);
        final details = _Details(Store(
          id: _storeId,
          nameAr: 'مطعم تجريبي',
          nameEn: 'Test Diner',
          mainCategoryId: _storeId,
          isActive: true,
          isOpenNow: true,
          isDelivery: false,
          isDineIn: false,
          isPickup: true,
          instaPay: destination,
        ));
        final checkout = CheckoutCubit(
          PlaceOrderUseCase(_Orders(),
              ensureOpen:
                  EnsureStoreOpenUseCase(GetStoreDetailsUseCase(details))),
          _Tables(),
        );
        addTearDown(basket.close);
        addTearDown(checkout.close);
        await basket.load();
        await tester.pumpWidget(_localizedApp(
          locale: locale,
          scale: 2,
          home: MultiBlocProvider(providers: [
            BlocProvider.value(value: basket),
            BlocProvider.value(value: checkout),
          ], child: const CheckoutReviewPage()),
        ));
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<CheckoutMethodsRow>(find.byType(CheckoutMethodsRow))
                .selected,
            CheckoutMethod.pickup);
        final delivery = find.byKey(const ValueKey('checkout_method_delivery'));
        final dineIn = find.byKey(const ValueKey('checkout_method_dineIn'));
        expect(tester.widget<InkWell>(delivery).onTap, isNull);
        expect(tester.widget<InkWell>(dineIn).onTap, isNull);
        final scroll = find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first;
        if (destination != null) {
          final choice = find.byKey(_instaPayChoice);
          await tester.scrollUntilVisible(choice, 220, scrollable: scroll);
          await tester.pumpAndSettle();
          await tester.tap(choice.hitTestable());
          await tester.pumpAndSettle();
          expect(find.text(copy.instaPayRecipient(destination.recipient)),
              findsNothing);
          expect(find.byKey(const Key('checkout_instapay_mark')), findsOneWidget);
          final cash = tester.widget<ListTile>(
              find.byKey(const Key('checkout_payment_cash')));
          expect((cash.leading as Icon).icon, Icons.payments_outlined);
          expect(find.byKey(_openLink), findsNothing);
          await tester.tap(find.widgetWithText(FilledButton, copy.submit));
          await tester.pumpAndSettle();
          expect(find.text(copy.instaPayConfirmTitle), findsOneWidget);
          expect(
              find.text(copy.instaPayConfirmMessage(
                  opensLink: destination.link != null)),
              findsOneWidget);
          expect(find.text(copy.instaPayContinue), findsOneWidget);
          final cancel = find.byKey(const Key('checkout_send_cancel'));
          await tester.ensureVisible(cancel);
          await tester.pumpAndSettle();
          await tester.tap(cancel.hitTestable());
          await tester.pumpAndSettle();
          expect(find.byKey(_openLink), findsNothing);
        } else {
          await tester.scrollUntilVisible(find.text(copy.cash), 220,
              scrollable: scroll);
          expect(tester.widget<ListTile>(find.byKey(_instaPayChoice)).enabled, isFalse);
        }
        expect(tester.takeException(), isNull);
      }, skip: !CheckoutMethod.pickup.isConfirmed);
    }
  }
}
