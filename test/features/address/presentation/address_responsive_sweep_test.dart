import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/features/address/domain/entities/address.dart';
import 'package:luqma_app/features/address/domain/entities/address_label.dart';
import 'package:luqma_app/features/address/domain/usecases/get_my_addresses_use_case.dart';
import 'package:luqma_app/features/address/presentation/cubit/address_setup_cubit.dart';
import 'package:luqma_app/features/address/presentation/cubit/address_setup_state.dart';
import 'package:luqma_app/features/address/presentation/cubit/map_picker_cubit.dart';
import 'package:luqma_app/features/address/presentation/pages/address_details_page.dart';
import 'package:luqma_app/features/address/presentation/pages/address_setup_page.dart';
import 'package:luqma_app/features/address/presentation/pages/map_location_picker_page.dart';
import 'package:luqma_app/features/address/presentation/widgets/address_manager_sheet.dart';
import 'package:luqma_app/features/location/domain/entities/current_location_outcome.dart';
import 'package:luqma_app/features/location/domain/entities/location_coordinates.dart';
import 'package:luqma_app/features/location/domain/repositories/location_repository.dart';
import 'package:luqma_app/features/location/domain/usecases/get_current_location_use_case.dart';
import 'package:luqma_app/features/location/domain/usecases/request_location_permission_use_case.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/responsive_sweep.dart';

const _addresses = <Address>[
  Address(
    id: '1',
    label: AddressLabel.home,
    title: 'My family home near the big mosque',
    district: 'A district with a rather long name',
    city: 'Sohag',
    details: 'Building 12, floor 4, apartment 45, next to the pharmacy',
    latitude: 26.56,
    longitude: 31.69,
    isDefault: true,
  ),
  Address(
    id: '2',
    label: AddressLabel.work,
    title: 'Office',
    district: 'Downtown',
    city: 'Sohag',
    details: 'Floor 2',
    latitude: 26.57,
    longitude: 31.7,
    isDefault: false,
  ),
];

class _Addresses implements GetMyAddressesUseCase {
  @override
  Future<List<Address>> call() async => _addresses;
}

class _Location implements LocationRepository {
  @override
  Future<CurrentLocationOutcome> getCurrentLocation() async =>
      const LocationPermissionDenied();
  @override
  Future<CurrentLocationOutcome> requestLocationPermission(
          {required LocationPermissionRequestMode mode}) async =>
      const LocationPermissionDenied();
}

Widget _fakeMap(BuildContext context, LocationCoordinates center,
        ValueChanged<LatLng> onMoved, bool isDark) =>
    const ColoredBox(color: Colors.white);

void main() {
  setUp(() async {
    await sl.reset();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await configureDependencies(
        preferences: await SharedPreferences.getInstance());
    if (sl.isRegistered<MapPickerCubit>()) sl.unregister<MapPickerCubit>();
    final location = _Location();
    sl.registerFactory<MapPickerCubit>(() => MapPickerCubit(
          getCurrentLocationUseCase: GetCurrentLocationUseCase(location),
          requestLocationPermissionUseCase:
              RequestLocationPermissionUseCase(location),
        ));
  });
  tearDown(() => sl.reset());

  responsiveSweep('address details', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: AddressDetailsPage(
          coordinates: LocationCoordinates.fromMapSelection(
              latitude: 26.557, longitude: 31.694)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.byKey(const Key('address_details_submit')));
    await tester.pumpAndSettle();
  });

  for (final state in [
    const AddressSetupState(status: AddressSetupStatus.empty),
    const AddressSetupState(status: AddressSetupStatus.error),
    const AddressSetupState(
        status: AddressSetupStatus.populated, addresses: _addresses),
  ]) {
    responsiveSweep('address setup ${state.status}',
        (tester, locale, scale) async {
      await tester.pumpWidget(sweepApp(
        locale: locale,
        scale: scale,
        home: Scaffold(body: AddressSetupContent(state: state)),
      ));
      await tester.pump(const Duration(milliseconds: 500));
    });
  }

  responsiveSweep('map location picker', (tester, locale, scale) async {
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      home: const MapLocationPickerPage(mapBuilder: _fakeMap),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  });

  for (final locale in sweepLocales) {
    testWidgets(
        'short map keeps instructions and confirmation reachable $locale',
        (tester) async {
      tester.view.physicalSize = const Size(640, 320);
      tester.view.devicePixelRatio = 1;
      tester.view.padding =
          const FakeViewPadding(left: 28, top: 24, bottom: 16);
      addTearDown(tester.view.reset);
      LocationCoordinates? confirmed;
      await tester.pumpWidget(sweepApp(
        locale: locale,
        scale: 2,
        home: MapLocationPickerPage(
          mapBuilder: (context, center, onMoved, isDark) =>
              const SizedBox.expand(
            child:
                ColoredBox(key: Key('test_map_viewport'), color: Colors.white),
          ),
          onConfirmed: (value) => confirmed = value,
        ),
      ));
      await tester.pumpAndSettle();

      final copy = AppLocalizations(locale).address;
      final instructions = find.text(copy.mapPickerInstructions);
      final fallback = find.text(copy.mapPickerFallbackNotice);
      expect(tester.widget<Text>(instructions).maxLines, isNull);
      expect(tester.widget<Text>(fallback).maxLines, isNull);
      expect(tester.getSize(find.byKey(const Key('test_map_viewport'))).height,
          greaterThanOrEqualTo(72));
      final button = find.byKey(const Key('map_picker_confirm_button'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button.hitTestable());
      expect(confirmed, isNotNull);
      expect(tester.takeException(), isNull);
    });
  }

  responsiveSweep('address manager sheet', (tester, locale, scale) async {
    final cubit = AddressSetupCubit(getMyAddressesUseCase: _Addresses());
    addTearDown(cubit.close);
    await cubit.load();
    await tester.pumpWidget(sweepApp(
      locale: locale,
      scale: scale,
      wrap: (app) => BlocProvider.value(value: cubit, child: app),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAddressManagerSheet(context),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  });
}
