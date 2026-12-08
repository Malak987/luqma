import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/map/maplibre_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_sizes.dart';
import '../../../../core/di/service_locator.dart';
import '../../../location/domain/entities/location_coordinates.dart';
import '../cubit/map_picker_cubit.dart';
import '../cubit/map_picker_state.dart';

/// Interactive map location picker — MapLibre GL + OpenFreeMap.
///
/// Fills the screen with a pannable MapLibre map, a fixed centre pin,
/// recenter and confirm controls. Uses [MapLibreConfig] for light/dark
/// JSON styling (Luqma Ivory / Minimal Charcoal) loaded from local assets
/// `assets/map_styles/luqma_*.json` with full layer control (roads/casing,
/// buildings, water, parks, landuse, boundaries, labels, POIs). Synchronizes
/// with app theme without recreating the controller and preserves camera.
/// Burgundy `#7B1E28` branding for marker & recenter. No Google Maps SDK,
/// no API key, no billing. Location handling (GPS, permissions, Sohag fallback
/// 26.56,31.69) preserved via [MapPickerCubit].
class MapLocationPickerPage extends StatelessWidget {
  const MapLocationPickerPage({
    super.key,
    this.onConfirmed,
    this.mapBuilder,
    this.debugIsReleaseModeOverride,
    this.debugApiKeyOverride,
  });

  /// Called when the user confirms a location. If null, the page pops with
  /// the coordinates as a navigation result (typed forward for next phase).
  final ValueChanged<LocationCoordinates>? onConfirmed;

  /// For tests: builds the map area. When null, the real MapLibreMap is used.
  /// The callback receives the MapLibre [LatLng].
  final Widget Function(
    BuildContext context,
    LocationCoordinates center,
    ValueChanged<LatLng> onMapMoved,
    bool isDark,
  )? mapBuilder;

  /// Test-only override for release/debug mode. When null, uses real logic.
  final bool? debugIsReleaseModeOverride;

  /// Test-only override for API key (legacy seam kept for hardening tests).
  /// For MapLibre this is mapped to style availability — empty overrides
  /// simulate missing style configuration → localized config error.
  final String? debugApiKeyOverride;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<MapPickerCubit>(
      create: (_) => sl<MapPickerCubit>()..initialize(),
      child: _MapLocationPickerView(
        onConfirmed: onConfirmed,
        mapBuilder: mapBuilder,
        debugIsReleaseModeOverride: debugIsReleaseModeOverride,
        debugApiKeyOverride: debugApiKeyOverride,
      ),
    );
  }
}

class _MapLocationPickerView extends StatefulWidget {
  const _MapLocationPickerView({
    this.onConfirmed,
    this.mapBuilder,
    this.debugIsReleaseModeOverride,
    this.debugApiKeyOverride,
  });

  final ValueChanged<LocationCoordinates>? onConfirmed;
  final Widget Function(
    BuildContext context,
    LocationCoordinates center,
    ValueChanged<LatLng> onMapMoved,
    bool isDark,
  )? mapBuilder;
  final bool? debugIsReleaseModeOverride;
  final String? debugApiKeyOverride;

  @override
  State<_MapLocationPickerView> createState() => _MapLocationPickerViewState();
}

class _MapLocationPickerViewState extends State<_MapLocationPickerView> {
  MapLibreMapController? _mapController;
  String? _styleString;
  bool _styleLoadingFailed = false;
  bool _isProgrammaticMove = false;
  LatLng? _pendingCameraLatLng;

  /// How long our own camera animation counts as "programmatic", so its idle
  /// callback is not read back as a user move. A timer rather than a bare
  /// delayed callback, so it can be cancelled when the route goes away.
  static const Duration _programmaticMoveWindow = Duration(milliseconds: 500);
  Timer? _programmaticMoveTimer;

  // Keep last isDark to avoid redundant style updates.
  bool? _lastIsDark;

  @override
  void initState() {
    super.initState();
    // Preload initial style is done in build via brightness, but also
    // handle missing configuration seam.
  }

  @override
  void dispose() {
    // The controller belongs to MapLibreMap, which disposes it in its own
    // dispose(). Children unmount before their parent, so by the time this
    // runs the controller has already been torn down: calling dispose on it
    // here is exactly what threw
    // "A MapLibreMapController was used after being disposed".
    // Drop the reference and stop anything still in flight instead.
    _programmaticMoveTimer?.cancel();
    _mapController = null;
    super.dispose();
  }

  /// The controller, but only while [MapLibreMap] still owns it.
  ///
  /// The widget builds the controller and disposes it, so a reference to one it
  /// has already torn down must never be used. The map leaves the tree while
  /// this state stays mounted — while the picker is loading, when the style
  /// failed to load, or when the test seam replaces it — and every operation on
  /// a disposed controller throws.
  MapLibreMapController? get _liveController {
    final controller = _mapController;
    if (controller == null || controller.isDisposed) return null;
    return controller;
  }

  /// Determines if the platform configuration is missing (for graceful error).
  /// For MapLibre/OpenFreeMap there is no API key; missing config means
  /// style assets unavailable or provider unreachable. For tests we preserve
  /// the Google-Maps override seam: empty apiKey override → config error.
  bool _isMissingConfiguration({required bool isDark}) {
    if (widget.debugIsReleaseModeOverride != null ||
        widget.debugApiKeyOverride != null) {
      final apiKey = widget.debugApiKeyOverride ?? '';
      if (apiKey.isEmpty && widget.debugApiKeyOverride != null) {
        return true;
      }
      // Also treat explicit empty as missing when release override set
      if (widget.debugIsReleaseModeOverride == true && apiKey.isEmpty) {
        return true;
      }
    }
    if (_styleLoadingFailed) return true;
    return false;
  }

  Future<void> _ensureStyleLoaded(bool isDark) async {
    if (_styleLoadingFailed) return;
    // If already loaded same brightness, skip
    if (_lastIsDark == isDark && _styleString != null) return;
    try {
      final loaded = await MapLibreConfig.loadStyleString(
        isDark ? Brightness.dark : Brightness.light,
      );
      if (!mounted) return;
      if (!MapLibreConfig.isValidStyleJson(loaded)) {
        setState(() {
          _styleLoadingFailed = true;
        });
        return;
      }
      setState(() {
        _styleString = loaded;
        _lastIsDark = isDark;
        _styleLoadingFailed = false;
      });
      // If the controller already exists, update its style without recreating
      // the map: MapLibreMap reads styleString only when it builds, so the
      // running map has to be told about the new one explicitly. When the map
      // is not in the tree there is nothing to tell, and the next one picks the
      // new style up from styleString when it is built.
      final controller = _liveController;
      if (controller == null) return;
      try {
        await controller.setStyle(loaded);
      } catch (_) {
        // The map left the tree while the style was loading. Nothing to apply.
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _styleLoadingFailed = true;
      });
    }
  }

  Future<void> _moveCamera(LocationCoordinates coords,
      {bool preserveZoom = false}) async {
    final controller = _liveController;
    if (controller == null) return;
    if (!mounted) return;
    _programmaticMoveTimer?.cancel();
    _pendingCameraLatLng = null;
    _isProgrammaticMove = true;
    try {
      final zoom = coords.isDeviceDetected
          ? MapLibreConfig.gpsZoom
          : MapLibreConfig.fallbackZoom;
      final target = LatLng(coords.latitude, coords.longitude);
      await controller.animateCamera(preserveZoom
          ? CameraUpdate.newLatLng(target)
          : CameraUpdate.newLatLngZoom(target, zoom));
    } catch (_) {
      // Controller may not be attached yet (e.g., in tests with fake builder)
    } finally {
      // Our own animation must not be read back as a user move. The timer is
      // cancelled in dispose, so it can never fire into a dead state.
      _programmaticMoveTimer = Timer(_programmaticMoveWindow, () {
        if (!mounted) return;
        _pendingCameraLatLng = null;
        _isProgrammaticMove = false;
      });
    }
  }

  /// Receives the controller [MapLibreMap] built for us.
  ///
  /// This is a reference, not ownership: the widget that created the controller
  /// disposes it, and it hands out a new one whenever the map is rebuilt (the
  /// picker reloads its location on every entry). Nothing here may dispose it,
  /// and every use goes through [_liveController].
  void _onMapCreated(MapLibreMapController controller, bool isDark) {
    _mapController = controller;
    _lastIsDark = isDark;
    // Style is already set via styleString; no extra apply needed.
  }

  Future<void> _updateStyleIfNeeded(bool isDark) async {
    if (_lastIsDark == isDark) return;
    await _ensureStyleLoaded(isDark);
  }

  String _localizedError(BuildContext context, String? code) {
    if (code == null) return '';
    final l10n = AppLocalizations.of(context).address;
    if (code == 'service_disabled') return l10n.mapPickerErrorServiceDisabled;
    if (code == 'permission_denied') return l10n.mapPickerErrorPermissionDenied;
    if (code == 'permission_permanently_denied') {
      return l10n.mapPickerErrorPermanentlyDenied;
    }
    if (code.startsWith('retrieval_failed')) {
      return l10n.mapPickerErrorRetrievalFailed;
    }
    if (code == 'permission_required') {
      return l10n.mapPickerErrorPermissionDenied;
    }
    return l10n.mapPickerErrorRetrievalFailed;
  }

  void _confirm(BuildContext context) {
    final picker = context.read<MapPickerCubit>();
    final pending = _pendingCameraLatLng;
    if (!_isProgrammaticMove && pending != null) picker.onMapMoved(pending);
    picker.confirmSelection();
    final coords = picker.state.confirmed;
    if (coords == null) return;
    if (widget.onConfirmed case final callback?) {
      callback(coords);
    } else {
      Navigator.of(context).pop<LocationCoordinates>(coords);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context).address;
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Kick off style load if not yet loaded
    if (_styleString == null &&
        !_styleLoadingFailed &&
        widget.mapBuilder == null) {
      // Trigger async load; show loading until done
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureStyleLoaded(isDark);
      });
    }

    // Theme sync without recreating controller — update style if brightness
    // changed and the map is still there to update.
    if (_liveController != null && _lastIsDark != isDark) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateStyleIfNeeded(isDark);
      });
    }

    return BlocListener<MapPickerCubit, MapPickerState>(
      listenWhen: (prev, curr) =>
          (prev.status == MapPickerStatus.loading ||
              prev.status == MapPickerStatus.locating) &&
          curr.status == MapPickerStatus.ready &&
          !curr.isFallback &&
          prev.selected != curr.selected,
      listener: (ctx, st) => _moveCamera(st.selected),
      child: BlocBuilder<MapPickerCubit, MapPickerState>(
        builder: (context, state) {
          return Scaffold(
            key: const Key('map_picker_page'),
            backgroundColor: colors.background,
            appBar: AppBar(
              backgroundColor: colors.background,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              centerTitle: true,
              title: Text(
                l10n.mapPickerTitle,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: colors.headingText,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              leading: IconButton(
                icon: Icon(Icons.arrow_back, color: colors.headingText),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            body: SafeArea(
              top: false,
              bottom: false,
              child: LayoutBuilder(builder: (context, constraints) {
                final height = constraints.maxHeight;
                final compact = height < 480 ||
                    constraints.maxWidth < AppSizes.compactWidth;
                final shortLandscape =
                    height < 360 && constraints.maxWidth >= 480;
                return Column(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                          maxHeight: height * (shortLandscape ? .20 : .28)),
                      child: SingleChildScrollView(
                        primary: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Instructions
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical:
                                    compact ? AppSpacing.xxs : AppSpacing.sm,
                              ),
                              child: Text(
                                l10n.mapPickerInstructions,
                                key: const Key('map_picker_instructions'),
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: colors.mutedText,
                                    ),
                              ),
                            ),
                            // Subtle fallback indicator
                            if (state.isFallback && state.isReady)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.xs,
                                ),
                                child: Container(
                                  key: const Key(
                                      'map_picker_fallback_indicator'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.md,
                                    vertical: AppSpacing.sm,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.elevatedSurface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.location_off_outlined,
                                        size: 16,
                                        color: colors.mutedText,
                                      ),
                                      const SizedBox(width: AppSpacing.xs),
                                      Flexible(
                                        child: Text(
                                          l10n.mapPickerFallbackNotice,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                  color: colors.mutedText),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    // Map area
                    Expanded(
                      child: Stack(
                        children: [
                          // Map or loading — polished per theme, minimal noise
                          if (state.isLoading)
                            Container(
                              key: const Key('map_picker_loading'),
                              color: isDark
                                  ? const Color(0xFF1A1A1A)
                                  : const Color(0xFFF6F6F3),
                              child: Center(
                                child: CircularProgressIndicator(
                                  color: colors.primary,
                                ),
                              ),
                            )
                          else
                            _buildMapArea(
                              context,
                              state.selected,
                              colors,
                              isDark,
                              state,
                            ),
                          // Recenter control
                          PositionedDirectional(
                            top: AppSpacing.md,
                            end: AppSpacing.md,
                            child: _RecenterButton(
                              isLocating: state.isLocating,
                              onPressed: () =>
                                  context.read<MapPickerCubit>().recenter(),
                            ),
                          ),
                          // Attribution — RTL-aware, always visible, OpenFreeMap
                          PositionedDirectional(
                            start: AppSpacing.sm,
                            bottom: AppSpacing.sm,
                            child: Container(
                              key: const Key('map_picker_attribution'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (isDark
                                        ? const Color(0xFF1A1A1A)
                                        : colors.surface)
                                    .withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : colors.border.withValues(alpha: 0.6),
                                ),
                              ),
                              child: Text(
                                l10n.mapPickerAttribution,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: colors.mutedText,
                                      fontSize: 10,
                                    ),
                              ),
                            ),
                          ),
                          // Permission / retrieval error banner
                          if (state.errorMessage != null)
                            Positioned(
                              left: AppSpacing.md,
                              right: AppSpacing.md,
                              bottom: AppSpacing.md,
                              child: Container(
                                key: const Key('map_picker_error'),
                                padding: const EdgeInsets.all(AppSpacing.sm),
                                decoration: BoxDecoration(
                                  color: colors.elevatedSurface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                                child: Text(
                                  _localizedError(context, state.errorMessage),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color:
                                            Theme.of(context).colorScheme.error,
                                      ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _MapConfirmationPanel(
                      state: state,
                      colors: colors,
                      compact: compact,
                      sideBySide: shortLandscape,
                      maxScrollHeight: height * (shortLandscape ? .30 : .52),
                      onConfirm: () => _confirm(context),
                    ),
                  ],
                );
              }),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMapArea(
    BuildContext context,
    LocationCoordinates center,
    AppSemanticColors colors,
    bool isDark,
    MapPickerState state,
  ) {
    // Graceful handling of missing style configuration — never fake tiles.
    if (_isMissingConfiguration(isDark: isDark)) {
      final l10n = AppLocalizations.of(context).address;
      return Container(
        key: const Key('map_picker_config_error'),
        color: isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF6F6F3),
        child: Center(
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.map_outlined,
                  size: 48,
                  color: colors.mutedText,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.mapPickerConfigErrorTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.headingText,
                        fontWeight: FontWeight.w700,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l10n.mapPickerConfigErrorBody,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.mutedText,
                      ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Test seam: fake builder overrides real MapLibreMap.
    if (widget.mapBuilder != null) {
      return widget.mapBuilder!(
        context,
        center,
        (latLng) => context.read<MapPickerCubit>().onMapMoved(latLng),
        isDark,
      );
    }

    // While style is loading, show placeholder with theme background
    final styleString = _styleString;
    if (styleString == null) {
      return Container(
        key: const Key('map_picker_map_loading'),
        color: isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF6F6F3),
        child: Center(
          child: CircularProgressIndicator(color: colors.primary),
        ),
      );
    }

    // MapLibre — preserves camera, zoom, and selection.
    // Theme switching updates style via setStyle without recreating controller.
    return Stack(
      key: const Key('map_picker_map'),
      children: [
        // Background ensures minimal ivory/charcoal before tiles load
        Positioned.fill(
          child: ColoredBox(
            color: isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF6F6F3),
          ),
        ),
        MapLibreMap(
          // Do NOT use ValueKey that recreates map on theme change — preserve controller.
          // Style is updated via controller.setStyle / styleString change.
          styleString: styleString,
          initialCameraPosition: MapLibreConfig.cameraFor(
            LatLng(center.latitude, center.longitude),
            zoom: state.isFallback
                ? MapLibreConfig.fallbackZoom
                : MapLibreConfig.gpsZoom,
          ),
          onMapCreated: (controller) => _onMapCreated(controller, isDark),
          onStyleLoadedCallback: () {
            // Style loaded, ready for interaction
          },
          onMapClick: (point, latLng) {
            final picker = context.read<MapPickerCubit>();
            if (picker.state.isLocating) return;
            picker.onMapMoved(latLng, explicit: true);
            unawaited(_moveCamera(picker.state.selected, preserveZoom: true));
          },
          onCameraMove: (position) {
            // Track pending position; don't emit continuously.
            _pendingCameraLatLng = position.target;
          },
          onCameraIdle: () {
            final pending = _pendingCameraLatLng;
            _pendingCameraLatLng = null;
            if (!mounted || _isProgrammaticMove || pending == null) return;
            context.read<MapPickerCubit>().onMapMoved(pending);
          },
          minMaxZoomPreference: MinMaxZoomPreference(
            MapLibreConfig.minZoom,
            MapLibreConfig.maxZoom,
          ),
          compassEnabled: false,
          rotateGesturesEnabled: true,
          scrollGesturesEnabled: true,
          tiltGesturesEnabled: false,
          zoomGesturesEnabled: true,
          myLocationEnabled: false,
          myLocationRenderMode: MyLocationRenderMode.normal,
          myLocationTrackingMode: MyLocationTrackingMode.none,
          attributionButtonPosition: AttributionButtonPosition.bottomRight,
        ),
        // Fixed centre pin — Burgundy from theme token
        const Center(
          child: _CenterPin(),
        ),
      ],
    );
  }
}

class _MapConfirmationPanel extends StatelessWidget {
  const _MapConfirmationPanel({
    required this.state,
    required this.colors,
    required this.compact,
    required this.sideBySide,
    required this.maxScrollHeight,
    required this.onConfirm,
  });

  final MapPickerState state;
  final AppSemanticColors colors;
  final bool compact, sideBySide;
  final double maxScrollHeight;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final copy = AppLocalizations.of(context).address;
    final textTheme = Theme.of(context).textTheme;
    final details = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          copy.mapPickerCoordinatesLabel(
              state.selected.latitude, state.selected.longitude),
          key: const Key('map_picker_coordinates'),
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(color: colors.mutedText),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          state.isFallback
              ? copy.mapPickerIsApproximateLabel
              : state.selected.isDeviceDetected
                  ? copy.mapPickerIsDeviceLabel
                  : copy.mapPickerIsManualLabel,
          key: const Key('map_picker_source_label'),
          textAlign: TextAlign.center,
          style: textTheme.labelSmall?.copyWith(
            color: state.isFallback ? colors.mutedText : colors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
    final confirm = SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        key: const Key('map_picker_confirm_button'),
        onPressed: state.isLoading || state.isLocating ? null : onConfirm,
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
        ),
        child: Text(copy.mapPickerConfirm),
      ),
    );

    return Container(
      key: const Key('map_picker_bottom_panel'),
      padding: EdgeInsets.all(compact ? AppSpacing.sm : AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: sideBySide
            ? Row(children: [
                Expanded(child: _scrollable(details)),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: confirm),
              ])
            : _scrollable(Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  details,
                  SizedBox(height: compact ? AppSpacing.xs : AppSpacing.sm),
                  confirm,
                ],
              )),
      ),
    );
  }

  Widget _scrollable(Widget content) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxScrollHeight),
        child: SingleChildScrollView(primary: false, child: content),
      );
}

class _CenterPin extends StatelessWidget {
  const _CenterPin();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return IgnorePointer(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.location_on,
            key: const Key('map_picker_center_pin'),
            size: 48,
            color: colors.primary,
            semanticLabel: 'Selected location pin',
          ),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.3),
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecenterButton extends StatelessWidget {
  const _RecenterButton({required this.isLocating, required this.onPressed});

  final bool isLocating;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final l10n = AppLocalizations.of(context).address;
    return FilledButton.icon(
      key: const Key('map_picker_recenter_button'),
      style: FilledButton.styleFrom(
        elevation: 3,
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
      ),
      onPressed: isLocating ? null : onPressed,
      icon: isLocating
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.my_location_rounded),
      label: Text(l10n.mapPickerRecenter),
    );
  }
}

/// Exposed for tests to verify tile config without importing map internals.
class MapPickerTestHelper {
  static const String attribution = '© OpenFreeMap';
  static const String urlTemplate = 'https://tiles.openfreemap.org/planet';
}
