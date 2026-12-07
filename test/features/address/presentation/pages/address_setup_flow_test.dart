import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/address/domain/entities/address.dart';
import 'package:luqma_app/features/address/domain/entities/address_draft.dart';
import 'package:luqma_app/features/address/domain/entities/address_label.dart';
import 'package:luqma_app/features/address/domain/repositories/address_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:luqma_app/features/address/domain/usecases/get_my_addresses_use_case.dart';
import 'package:luqma_app/features/address/presentation/cubit/address_setup_cubit.dart';
import 'package:luqma_app/features/address/presentation/cubit/address_setup_state.dart';
import 'package:luqma_app/features/address/presentation/pages/address_details_page.dart';
import 'package:luqma_app/features/address/presentation/pages/address_setup_page.dart';
import 'package:luqma_app/features/location/domain/entities/location_coordinates.dart';
import 'package:luqma_app/core/routing/app_router.dart';

import '../../../../support/offline_dio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() async {
    await sl.reset();
  });

  Future<void> configureForFlow({
    required List<Address> initialAddresses,
    required List<Address> afterCreateAddresses,
  }) async {
    await sl.reset();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sl.registerSingleton<AddressRepository>(
      _SequencedAddressRepository(
        initial: initialAddresses,
        afterCreate: afterCreateAddresses,
      ),
    );
    registerOfflineDio();
    await configureDependencies(preferences: prefs);
  }

  testWidgets(
      'creating an address from a picked point refreshes the empty gate state',
      (tester) async {
    final createdAddress = Address(
      id: '1',
      label: AddressLabel.home,
      title: 'My Home',
      district: 'District',
      city: 'Sohag',
      details: 'Building 1',
      latitude: 26.557,
      longitude: 31.694,
      isDefault: true,
    );

    await configureForFlow(
      initialAddresses: [],
      afterCreateAddresses: [createdAddress],
    );

    // Start at address setup (gate empty)
    final cubit = sl<AddressSetupCubit>();
    addTearDown(cubit.close);
    await cubit.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: BlocProvider<AddressSetupCubit>.value(
          value: cubit,
          child: const AddressSetupPage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('address_empty_state')), findsOneWidget);

    // Supply the coordinates the map picker would return.
    final testCoords = LocationCoordinates.fromMapSelection(
      latitude: 26.557,
      longitude: 31.694,
    );

    // Simulate details page submission
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: AddressDetailsPage(
          coordinates: testCoords,
          onAddressCreated: () async {
            // Mimic AddressSetupPage handler's refresh after details success
            await cubit.load();
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(
        find.byKey(const Key('address_details_title_field')), 'My Home');
    await tester.enterText(
        find.byKey(const Key('address_details_district_field')), 'District');
    await tester.enterText(
        find.byKey(const Key('address_details_city_field')), 'Sohag');
    await tester.enterText(
        find.byKey(const Key('address_details_details_field')), 'Building 1');

    final submit = find.byKey(const Key('address_details_submit'));
    await tester.ensureVisible(submit);
    await tester.pump();
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Verify Create was called with correct payload
    final repo = sl<AddressRepository>() as _SequencedAddressRepository;
    expect(repo.createCalls, 1);
    expect(repo.lastDraft!.title, 'My Home');
    expect(repo.lastDraft!.latitude, 26.557);
    expect(repo.lastDraft!.isDefault, isTrue);

    expect(repo.getMyAddressesCalls, 2);
    expect(cubit.state.status, AddressSetupStatus.populated);
    expect(cubit.state.addresses.single.id, createdAddress.id);
  });

  testWidgets('gate reacts correctly to updated address state after creation',
      (tester) async {
    final fakeRepo = _FakeAddressRepository(addresses: []);
    final getMy = GetMyAddressesUseCase(fakeRepo);
    final cubit = AddressSetupCubit(getMyAddressesUseCase: getMy);
    await cubit.load();
    await tester.pump();
    expect(cubit.state.status, AddressSetupStatus.empty);

    // Simulate successful creation then refresh returning populated
    fakeRepo.addresses = [
      const Address(
        id: '1',
        label: AddressLabel.home,
        title: 'Home',
        district: 'D',
        city: 'C',
        details: 'Det',
        latitude: 26.5,
        longitude: 31.6,
        isDefault: true,
      )
    ];
    await cubit.load();
    await tester.pump();
    expect(cubit.state.status, AddressSetupStatus.populated);
    expect(cubit.state.addresses, hasLength(1));

    await cubit.close();
  });
}

class _SequencedAddressRepository implements AddressRepository {
  @override
  Future<Address> updateAddress({
    required String id,
    required AddressDraft address,
  }) =>
      throw UnimplementedError('updateAddress is not exercised by this test');

  _SequencedAddressRepository({
    required this.initial,
    required this.afterCreate,
  });

  final List<Address> initial;
  final List<Address> afterCreate;
  int getMyAddressesCalls = 0;
  int createCalls = 0;
  AddressDraft? lastDraft;

  @override
  Future<List<Address>> getMyAddresses() async {
    getMyAddressesCalls++;
    if (getMyAddressesCalls == 1) return initial;
    return afterCreate;
  }

  @override
  Future<void> createAddress(AddressDraft address) async {
    createCalls++;
    lastDraft = address;
  }
}

class _FakeAddressRepository implements AddressRepository {
  _FakeAddressRepository({required this.addresses});

  List<Address> addresses;
  int getMyAddressesCalls = 0;

  @override
  Future<List<Address>> getMyAddresses() async {
    getMyAddressesCalls++;
    return addresses;
  }

  @override
  Future<void> createAddress(AddressDraft address) async {}

  @override
  Future<Address> updateAddress({
    required String id,
    required AddressDraft address,
  }) =>
      throw UnimplementedError('updateAddress is not exercised by this test');
}
