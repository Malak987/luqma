import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show OneSequenceGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/routing/app_router.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/address/domain/entities/address.dart';
import 'package:luqma_app/features/address/domain/entities/address_draft.dart';
import 'package:luqma_app/features/address/domain/entities/address_label.dart';
import 'package:luqma_app/features/address/domain/repositories/address_repository.dart';
import 'package:luqma_app/features/address/domain/usecases/get_my_addresses_use_case.dart';
import 'package:luqma_app/features/address/presentation/cubit/address_setup_cubit.dart';
import 'package:luqma_app/features/address/presentation/widgets/address_manager_sheet.dart';
import 'package:luqma_app/features/location/domain/entities/current_location_outcome.dart';
import 'package:luqma_app/features/location/domain/entities/location_coordinates.dart';
import 'package:luqma_app/features/location/domain/repositories/location_repository.dart';
import 'package:luqma_app/features/location/domain/usecases/get_current_location_use_case.dart';
import 'package:luqma_app/features/location/domain/usecases/request_location_permission_use_case.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A [MapLibrePlatform] that lets the **genuine** [MapLibreMap] widget build a
/// real [MapLibreMapController] with no native platform view, so the whole
/// add-address chain runs against the real map widget and its real disposal.
class _FakeMapPlatform extends MapLibrePlatform {
  int controllerCreations = 0;
  int disposeCount = 0;

  int _nextViewId = 1;
  bool _viewCreated = false;

  @override
  Future<void> initPlatform(int id) async => controllerCreations++;

  @override
  Widget buildView(
    Map<String, dynamic> creationParams,
    OnPlatformViewCreatedCallback onPlatformViewCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers,
  ) {
    if (!_viewCreated) {
      _viewCreated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onPlatformViewCreated(_nextViewId++);
      });
    }
    return const SizedBox(key: Key('fake_platform_view'));
  }

  @override
  Future<bool?> animateCamera(CameraUpdate cameraUpdate,
      {Duration? duration}) async {
    return true;
  }

  @override
  Future<bool?> moveCamera(CameraUpdate cameraUpdate) async => true;

  @override
  void dispose() {
    disposeCount++;
    super.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLocationRepository implements LocationRepository {
  @override
  Future<CurrentLocationOutcome> getCurrentLocation() async =>
      CurrentLocationSuccess(
        LocationCoordinates.fromDevice(latitude: 26.56, longitude: 31.69),
      );

  @override
  Future<CurrentLocationOutcome> requestLocationPermission({
    required LocationPermissionRequestMode mode,
  }) async =>
      CurrentLocationSuccess(
        LocationCoordinates.fromDevice(latitude: 26.56, longitude: 31.69),
      );
}

class _FakeAddressRepository implements AddressRepository {
  _FakeAddressRepository(this._addresses);

  final List<Address> _addresses;

  final List<AddressDraft> createdDrafts = <AddressDraft>[];

  @override
  Future<List<Address>> getMyAddresses() async => _addresses;

  @override
  Future<void> createAddress(AddressDraft address) async =>
      createdDrafts.add(address);

  @override
  Future<Address> updateAddress({
    required String id,
    required AddressDraft address,
  }) async =>
      _addresses.firstWhere((a) => a.id == id);
}

const Address _home = Address(
  id: 'home-1',
  label: AddressLabel.home,
  title: 'My flat',
  district: 'Minya',
  city: 'El Minya',
  details: 'Flat 3',
  latitude: 28.1,
  longitude: 30.75,
  isDefault: true,
);

const Address _work = Address(
  id: 'work-1',
  label: AddressLabel.work,
  title: 'Office',
  district: 'Downtown',
  city: 'El Minya',
  details: 'Floor 2',
  latitude: 28.11,
  longitude: 30.76,
  isDefault: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeMapPlatform platform;
  late MapLibrePlatform Function() originalFactory;
  late _FakeAddressRepository addressRepository;

  setUp(() async {
    originalFactory = MapLibrePlatform.createInstance;
    platform = _FakeMapPlatform();
    MapLibrePlatform.createInstance = () => platform;

    await sl.reset();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await configureDependencies(preferences: prefs);

    if (sl.isRegistered<LocationRepository>()) sl.unregister<LocationRepository>();
    if (sl.isRegistered<GetCurrentLocationUseCase>()) {
      sl.unregister<GetCurrentLocationUseCase>();
    }
    if (sl.isRegistered<RequestLocationPermissionUseCase>()) {
      sl.unregister<RequestLocationPermissionUseCase>();
    }
    if (sl.isRegistered<AddressRepository>()) sl.unregister<AddressRepository>();
    if (sl.isRegistered<GetMyAddressesUseCase>()) {
      sl.unregister<GetMyAddressesUseCase>();
    }
    if (sl.isRegistered<AddressSetupCubit>()) sl.unregister<AddressSetupCubit>();

    sl.registerLazySingleton<LocationRepository>(_FakeLocationRepository.new);
    sl.registerLazySingleton<GetCurrentLocationUseCase>(
      () => GetCurrentLocationUseCase(sl<LocationRepository>()),
    );
    sl.registerLazySingleton<RequestLocationPermissionUseCase>(
      () => RequestLocationPermissionUseCase(sl<LocationRepository>()),
    );
    addressRepository = _FakeAddressRepository(const <Address>[_home, _work]);
    sl.registerLazySingleton<AddressRepository>(() => addressRepository);
    sl.registerLazySingleton<GetMyAddressesUseCase>(
      () => GetMyAddressesUseCase(sl<AddressRepository>()),
    );
    sl.registerFactory<AddressSetupCubit>(
      () => AddressSetupCubit(getMyAddressesUseCase: sl<GetMyAddressesUseCase>()),
    );
  });

  tearDown(() async {
    MapLibrePlatform.createInstance = originalFactory;
    await sl.reset();
  });

  /// Pumps until the genuine [MapLibreMap] has built its controller.
  Future<void> pumpUntilMapReady(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (platform.controllerCreations > 0 &&
          find.byKey(const Key('map_picker_confirm_button'))
              .evaluate()
              .isNotEmpty) {
        return;
      }
    }
    fail('the map picker never became ready');
  }

  Future<AddressSetupCubit> pumpHost(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final cubit = sl<AddressSetupCubit>();
    await cubit.load();

    await tester.pumpWidget(
      BlocProvider<AddressSetupCubit>.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          onGenerateRoute: AppRouter.onGenerateRoute,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const Key('open_address_sheet'),
                  onPressed: () => showAddressManagerSheet(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return cubit;
  }

  group('add-address flow through the real map picker', () {
    testWidgets('confirming a location and saving creates exactly one address',
        (tester) async {
      final cubit = await pumpHost(tester);

      await tester.tap(find.byKey(const Key('open_address_sheet')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const Key('address_add_button_populated')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('map_picker_page')), findsOneWidget);
      await pumpUntilMapReady(tester);

      await tester.tap(find.byKey(const Key('map_picker_confirm_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('address_details_page')), findsOneWidget);

      await tester.enterText(
          find.byKey(const Key('address_details_title_field')), 'My place');
      await tester.enterText(
          find.byKey(const Key('address_details_district_field')), 'District');
      await tester.enterText(
          find.byKey(const Key('address_details_city_field')), 'Sohag');
      await tester.enterText(
          find.byKey(const Key('address_details_details_field')), 'Building 1');
      await tester.pump();

      await tester.tap(find.byKey(const Key('address_details_submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(addressRepository.createdDrafts, hasLength(1));
      expect(addressRepository.createdDrafts.single.title, 'My place');
      // The map went away exactly once, with the widget that owned it.
      expect(platform.disposeCount, platform.controllerCreations);
      expect(tester.takeException(), isNull);
      expect(cubit.state.addresses, hasLength(2));
    });
  });
}
