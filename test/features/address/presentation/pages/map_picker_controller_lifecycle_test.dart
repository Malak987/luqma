import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart' show OneSequenceGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:luqma_app/core/di/service_locator.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/features/address/presentation/cubit/map_picker_cubit.dart';
import 'package:luqma_app/features/address/presentation/pages/map_location_picker_page.dart';
import 'package:luqma_app/features/location/domain/entities/current_location_outcome.dart';
import 'package:luqma_app/features/location/domain/entities/location_coordinates.dart';
import 'package:luqma_app/features/location/domain/repositories/location_repository.dart';
import 'package:luqma_app/features/location/domain/usecases/get_current_location_use_case.dart';
import 'package:luqma_app/features/location/domain/usecases/request_location_permission_use_case.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A [MapLibrePlatform] that lets the **genuine** [MapLibreMap] widget build a
/// real [MapLibreMapController] without any native platform view.
///
/// This is the seam that makes the ownership contract testable: the real widget
/// still creates the controller and still disposes it in its own `dispose()`,
/// so a page that also disposes it hits exactly the same double-dispose it hits
/// on a device — only without tiles, WebGL or a device. One instance stands for
/// one map, as on every platform.
class _FakeMapPlatform extends MapLibrePlatform {
  /// How many controllers were created, counted from [initPlatform], which the
  /// real widget calls exactly once per controller it builds.
  int controllerCreations = 0;

  /// How many times [dispose] ran. [MapLibreMapController.dispose] ends with
  /// `_maplibrePlatform.dispose()`, so this counts controller disposals.
  int disposeCount = 0;

  /// Style strings the page pushed through [MapLibreMapController.setStyle].
  final List<String> appliedStyles = <String>[];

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
    // Mirror the real platforms: the view exists one frame later, and the
    // controller is built from the id it reports. Like them, the view is
    // created once — MapLibreMap rebuilds on every update, and a second
    // callback would try to complete an already-completed controller.
    if (!_viewCreated) {
      _viewCreated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onPlatformViewCreated(_nextViewId++);
      });
    }
    return const SizedBox(key: Key('fake_platform_view'));
  }

  @override
  Future<void> setStyle(String styleString) async =>
      appliedStyles.add(styleString);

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

/// Collects every [_FakeMapPlatform] the widget tree builds, so the whole
/// history of a test can be counted across maps and re-entries.
class _PlatformRecorder {
  final List<_FakeMapPlatform> platforms = <_FakeMapPlatform>[];

  int get controllerCreations =>
      platforms.fold(0, (sum, p) => sum + p.controllerCreations);

  int get disposeCount => platforms.fold(0, (sum, p) => sum + p.disposeCount);

  List<String> get appliedStyles =>
      platforms.expand((p) => p.appliedStyles).toList();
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _PlatformRecorder recorder;
  late MapLibrePlatform Function() originalFactory;

  setUp(() async {
    originalFactory = MapLibrePlatform.createInstance;
    recorder = _PlatformRecorder();
    MapLibrePlatform.createInstance = () {
      final platform = _FakeMapPlatform();
      recorder.platforms.add(platform);
      return platform;
    };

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
    if (sl.isRegistered<MapPickerCubit>()) sl.unregister<MapPickerCubit>();

    sl.registerLazySingleton<LocationRepository>(_FakeLocationRepository.new);
    sl.registerLazySingleton<GetCurrentLocationUseCase>(
      () => GetCurrentLocationUseCase(sl<LocationRepository>()),
    );
    sl.registerLazySingleton<RequestLocationPermissionUseCase>(
      () => RequestLocationPermissionUseCase(sl<LocationRepository>()),
    );
    sl.registerFactory<MapPickerCubit>(
      () => MapPickerCubit(
        getCurrentLocationUseCase: sl<GetCurrentLocationUseCase>(),
        requestLocationPermissionUseCase: sl<RequestLocationPermissionUseCase>(),
      ),
    );
  });

  tearDown(() async {
    MapLibrePlatform.createInstance = originalFactory;
    await sl.reset();
  });

  /// Pumps until the genuine [MapLibreMap] has built another controller, i.e.
  /// until `_onMapCreated` has run again after [alreadyCreated] controllers.
  Future<void> pumpUntilController(
    WidgetTester tester, {
    required int alreadyCreated,
  }) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (recorder.controllerCreations > alreadyCreated) return;
    }
    fail('the map controller was never created');
  }

  Widget wrap({required Brightness brightness}) {
    return MaterialApp(
      theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: const MapLocationPickerPage(),
    );
  }

  group('MapLocationPickerPage controller ownership', () {
    testWidgets(
        'the real MapLibreMap disposes the controller and the page does not '
        'dispose it a second time', (tester) async {
      await tester.pumpWidget(wrap(brightness: Brightness.light));
      await pumpUntilController(tester, alreadyCreated: 0);

      expect(recorder.controllerCreations, 1);
      expect(recorder.disposeCount, 0);

      // Tearing the whole subtree down runs the same unmount order a route pop
      // does: children before parents, all inside BuildOwner.finalizeTree.
      await tester.pumpWidget(const SizedBox(key: Key('picker_gone')));

      // Exactly once, by its owner. A second call is the reported crash:
      // ChangeNotifier.dispose asserts it has not been disposed already.
      expect(recorder.disposeCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the controller is disposed once across a re-entry',
        (tester) async {
      await tester.pumpWidget(wrap(brightness: Brightness.light));
      await pumpUntilController(tester, alreadyCreated: 0);

      // Leave the picker and come back, as repeating add-address does.
      await tester.pumpWidget(const SizedBox(key: Key('picker_gone')));
      expect(recorder.disposeCount, 1);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(wrap(brightness: Brightness.light));
      await pumpUntilController(tester, alreadyCreated: 1);

      // A second, independent controller — the first one is gone for good and
      // nothing reaches it any more.
      expect(recorder.controllerCreations, 2);
      expect(recorder.disposeCount, 1);

      await tester.pumpWidget(const SizedBox(key: Key('picker_gone')));
      expect(recorder.disposeCount, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('theme switching updates the live controller style',
        (tester) async {
      await tester.pumpWidget(wrap(brightness: Brightness.light));
      await pumpUntilController(tester, alreadyCreated: 0);
      final lightStyle = recorder.appliedStyles.length;

      await tester.pumpWidget(wrap(brightness: Brightness.dark));
      await tester.pump(const Duration(milliseconds: 100));

      // The camera and the controller survive; only the style is replaced.
      expect(recorder.controllerCreations, 1);
      expect(recorder.appliedStyles.length, greaterThan(lightStyle));
      expect(recorder.disposeCount, 0);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox(key: Key('picker_gone')));
      expect(recorder.disposeCount, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
