import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../domain/models/waze_event.dart';
import '../../../../domain/models/waze_tile_region.dart';
import '../../../core/waze_map_styles.dart';
import '../view_models/emergency_map_view_model.dart';
import 'feed_settings_dialog.dart';
import 'incident_detail_sheet.dart';

/// Pantalla principal del mapa de emergencias con cartografía base de Waze,
/// Splash Screen inicial (<= 2s), control de ciclo de vida en segundo plano,
/// confirmación de salida con botón atrás y desde configuración.
class EmergencyMapScreen extends StatefulWidget {
  const EmergencyMapScreen({
    super.key,
    required this.viewModel,
  });

  final EmergencyMapViewModel viewModel;

  @override
  State<EmergencyMapScreen> createState() => _EmergencyMapScreenState();
}

class _EmergencyMapScreenState extends State<EmergencyMapScreen>
    with WidgetsBindingObserver {
  final MapController _mapController = MapController();
  Timer? _splashTimer;
  bool _showSplash = true;
  bool _hasCenteredOnDeviceInitially = false;
  bool _showLayerFiltersBar = false;
  String? _selectedEventId;
  bool _isExitDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.viewModel.addListener(_onViewModelUpdated);
    widget.viewModel.initialize();

    // Mostrar la Splash Screen por máximo 1.5s (<= 2 segundos en total contando el arranque nativo)
    _splashTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _showSplash = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.viewModel.removeListener(_onViewModelUpdated);
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.viewModel.handleAppLifecycleState(state);
  }

  void _onViewModelUpdated() {
    if (!mounted) return;
    // Centrar automáticamente en la ubicación del dispositivo la primera vez que se resuelve
    if (!_hasCenteredOnDeviceInitially && !widget.viewModel.isLoading) {
      _hasCenteredOnDeviceInitially = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mapController.move(widget.viewModel.deviceLocation, 14.5);
        }
      });
    }
  }

  Future<void> _centerOnDeviceLocation() async {
    final LatLng coords = await widget.viewModel.refreshDeviceLocation();
    if (!mounted) return;
    _mapController.move(coords, 15.0);
  }

  void _fitToFeedBounds() {
    final snap = widget.viewModel.snapshot;
    if (snap?.bboxSouthWest != null && snap?.bboxNorthEast != null) {
      final bounds = LatLngBounds(snap!.bboxSouthWest!, snap.bboxNorthEast!);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(48),
          maxZoom: 16,
        ),
      );
    }
  }

  void _openIncidentBottomSheet(WazeEvent event) {
    setState(() {
      _selectedEventId = event.id;
    });

    if (event.location != null) {
      _mapController.move(event.location!, _mapController.camera.zoom);
    }

    final double? distanceMeters = event.location != null
        ? widget.viewModel.distanceFromDeviceMeters(event.location!)
        : null;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return IncidentDetailSheet(
          event: event,
          distanceMeters: distanceMeters,
          onCenterOnMap: () {
            Navigator.of(sheetContext).pop();
            if (event.location != null) {
              _mapController.move(event.location!, 16.5);
            }
          },
          onNavigateWithWaze: (destination) async {
            final ok = await widget.viewModel.navigateWithWaze(destination);
            if (!ok && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('No se pudo abrir Waze en este dispositivo.'),
                ),
              );
            }
          },
        );
      },
    ).whenComplete(() {
      if (mounted) {
        setState(() {
          _selectedEventId = null;
        });
      }
    });
  }

  Future<void> _showExitConfirmationDialog() async {
    if (_isExitDialogOpen || !mounted) return;
    _isExitDialogOpen = true;

    final bool? shouldClose = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.power_settings_new_rounded, color: Color(0xFFB71C1C)),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                '¿Cerrar aplicación?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: const Text(
          '¿Deseas cerrar Waze Emergencias? La aplicación se detendrá por completo y no quedará ejecutándose en segundo plano.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB71C1C),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.exit_to_app_rounded, size: 18),
            label: const Text('Cerrar aplicación'),
          ),
        ],
      ),
    );

    _isExitDialogOpen = false;
    if (shouldClose == true) {
      await widget.viewModel.closeApplication();
    }
  }

  void _openSettingsDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => FeedSettingsDialog(
        currentFeedUrl: widget.viewModel.feedUrl,
        currentMinReliability: widget.viewModel.minReliability,
        currentRefreshIntervalMinutes: widget.viewModel.refreshIntervalMinutes,
        currentRegionOverride: widget.viewModel.manualRegionOverride,
        detectedRegion: WazeTileRegion.fromCoordinates(
          widget.viewModel.deviceLocation,
        ),
        appVersion: widget.viewModel.appVersion,
        appBuildNumber: widget.viewModel.appBuildNumber,
        onSave: ({
          required String feedUrl,
          required int minReliability,
          required int refreshIntervalMinutes,
          required WazeTileRegion? regionOverride,
        }) async {
          await widget.viewModel.updateConfiguration(
            newFeedUrl: feedUrl,
            newMinReliability: minReliability,
            newRefreshIntervalMinutes: refreshIntervalMinutes,
            regionOverride: regionOverride,
          );
          _fitToFeedBounds();
        },
        onRequestCloseApp: _showExitConfirmationDialog,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;

        if (_showSplash) {
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) {
                _showExitConfirmationDialog();
              }
            },
            child: _WazeSplashScreen(
              versionLabel: 'Versión ${vm.appVersion} (Build ${vm.appBuildNumber})',
            ),
          );
        }

        final snap = vm.snapshot;
        final int accidentsCount =
            snap?.countsByType[WazeEventType.accident] ?? 0;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              _showExitConfirmationDialog();
            }
          },
          child: Scaffold(
            appBar: AppBar(
              backgroundColor: const Color(0xFF1A237E),
              foregroundColor: Colors.white,
              elevation: 2,
              titleSpacing: 12,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.emergency_share_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Waze Emergencias',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Servidor: ${vm.activeTileRegion.id.toUpperCase()} • '
                        'Cada ${vm.refreshIntervalMinutes}m • '
                        '${snap?.isDemoData == true ? 'Modo Simulación Chile' : 'Partner Hub Live'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              // Contador rápido de accidentes activos
              Container(
                margin: const EdgeInsets.symmetric(vertical: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: accidentsCount > 0
                      ? Colors.red.shade700
                      : Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('💥', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 4),
                    Text(
                      '$accidentsCount',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Actualizar Feed ahora',
                onPressed: vm.isLoading ? null : () => vm.refreshFeed(),
                icon: vm.isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
              IconButton(
                tooltip: 'Configurar Feed Waze Partner Hub',
                onPressed: _openSettingsDialog,
                icon: const Icon(Icons.tune_rounded),
              ),
            ],
          ),
          body: Stack(
            children: [
              // 1. Mapa interactivo con teselas de Waze (`flutter_map`)
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: vm.deviceLocation,
                  initialZoom: 14.0,
                  minZoom: WazeTileRegion.minZoom, // 3.0
                  maxZoom: WazeTileRegion.maxZoom, // 18.0
                  // Norte siempre arriba: se deshabilita la rotación del mapa
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                ),
                children: [
                  // Capa base de teselas Waze (seleccionada según región)
                  TileLayer(
                    urlTemplate: vm.activeTileRegion.urlTemplate,
                    subdomains: WazeTileRegion.subdomains,
                    userAgentPackageName: 'cl.emergencias.waze_emergency_response',
                    maxZoom: WazeTileRegion.maxZoom,
                    minZoom: WazeTileRegion.minZoom,
                  ),

                  // Capa de polilíneas (jams y cierres de calzada), ordenadas por nivel ascendente
                  PolylineLayer(
                    polylines: [
                      for (final ev in vm.visiblePolylineEvents)
                        Polyline(
                          points: ev.coordinates,
                          color: WazeMapStyles.colorForJamLevel(ev.level),
                          strokeWidth:
                              WazeMapStyles.strokeWidthForJamLevel(ev.level),
                        ),
                    ],
                  ),

                  // Capa de marcadores: Unidad de emergencia + Incidentes de Waze
                  MarkerLayer(
                    markers: [
                      // Pin de la ubicación actual del dispositivo / unidad de emergencia
                      Marker(
                        point: vm.deviceLocation,
                        width: 68,
                        height: 68,
                        child: GestureDetector(
                          onTap: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  vm.isRealGps
                                      ? 'Tu ubicación GPS actual (${vm.deviceLocation.latitude.toStringAsFixed(4)}, ${vm.deviceLocation.longitude.toStringAsFixed(4)})'
                                      : (vm.locationStatusMessage ??
                                          'Ubicación base en Santiago, Chile'),
                                ),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                          child: const _EmergencyUnitPin(),
                        ),
                      ),

                      // Marcadores de accidentes y eventos críticos visibles
                      for (final ev in vm.visiblePointEvents)
                        Marker(
                          point: ev.location!,
                          width: ev.isMajorAccident ? 58 : 48,
                          height: ev.isMajorAccident ? 58 : 48,
                          child: GestureDetector(
                            onTap: () => _openIncidentBottomSheet(ev),
                            child: _IncidentMapMarker(
                              event: ev,
                              isSelected: ev.id == _selectedEventId,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),

              // 2. Banners de estado en la parte superior (Datos desactualizados / errores / filtros)
              Positioned(
                top: 10,
                left: 12,
                right: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Indicador de datos desactualizados (`isStale`) según contrato de Waze Partner API
                    if (snap != null && snap.isStale)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade900,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.cloud_off_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Datos desactualizados · última act. '
                                '${snap.fetchedAt.hour.toString().padLeft(2, '0')}:'
                                '${snap.fetchedAt.minute.toString().padLeft(2, '0')} '
                                '(conservando último mapa seguro)',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Error fatal solo si aún no hay ningún snapshot previo
                    if (vm.fatalError != null && snap == null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade800,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Error al conectar con el feed: ${vm.fatalError}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),

                    // Barra desplegable de filtros de eventos críticos (si está abierta)
                    if (_showLayerFiltersBar)
                      Card(
                        elevation: 4,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 6, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Capas de Incidentes en el Mapa',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () {
                                      vm.toggleAllCriticalEvents(
                                        !vm.hasSecondaryCriticalEventsEnabled,
                                      );
                                    },
                                    icon: Icon(
                                      vm.hasSecondaryCriticalEventsEnabled
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      vm.hasSecondaryCriticalEventsEnabled
                                          ? 'Solo Accidentes'
                                          : 'Mostrar Todos',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Cerrar panel de capas',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      setState(() {
                                        _showLayerFiltersBar = false;
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 20,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  for (final type in const [
                                    WazeEventType.accident,
                                    WazeEventType.roadClosure,
                                    WazeEventType.hazard,
                                    WazeEventType.trafficJam,
                                    WazeEventType.police,
                                  ])
                                    FilterChip(
                                      selected:
                                          vm.enabledEventTypes.contains(type),
                                      label: Text(
                                        '${type.emoji} ${type.pluralLabel} '
                                        '(${snap?.countsByType[type] ?? 0})',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      onSelected: (_) =>
                                          vm.toggleEventType(type),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // 3. Atribución requerida por Waze en la esquina inferior izquierda
              // Se respeta `viewPaddingOf(context)` (SafeArea) para evitar que quede
              // oculta detrás de la barra de navegación del sistema en Android 15 / Edge-to-Edge (ej. Motorola en vertical).
              Positioned(
                left: 12 + MediaQuery.viewPaddingOf(context).left,
                bottom: 16 + MediaQuery.viewPaddingOf(context).bottom,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: const [
                      BoxShadow(color: Colors.black12, blurRadius: 4),
                    ],
                  ),
                  child: Text(
                    '© Waze Livemap • Act: ${snap != null ? "${snap.fetchedAt.hour.toString().padLeft(2, '0')}:${snap.fetchedAt.minute.toString().padLeft(2, '0')}" : "--:--"}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ),
            ],
          ),

          // 4. Botones flotantes (FABs):
          // - Arriba: Volver a centrar en la ubicación actual del dispositivo
          // - Medio: Encuadrar incidentes del feed (mismo tamaño que ubicación actual)
          // - Abajo: Alternar eventos críticos opcionales (Capas)
          floatingActionButton: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Botón flotante superior: Volver a centrar en la ubicación actual del dispositivo
              FloatingActionButton(
                heroTag: 'fab_my_location',
                tooltip: 'Centrar en mi ubicación actual',
                backgroundColor: const Color(0xFF0099FF),
                foregroundColor: Colors.white,
                onPressed: _centerOnDeviceLocation,
                child: const Icon(Icons.my_location_rounded, size: 28),
              ),
              const SizedBox(height: 12),

              // Botón flotante intermedio para ajustar el mapa a todos los incidentes del feed
              FloatingActionButton(
                heroTag: 'fab_fit_bounds',
                tooltip: 'Ver área completa del feed',
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                onPressed: _fitToFeedBounds,
                child: const Icon(Icons.fit_screen_rounded, size: 28),
              ),
              const SizedBox(height: 12),

              // Botón flotante inferior para habilitar/deshabilitar otros eventos críticos
              FloatingActionButton.extended(
                heroTag: 'fab_critical_layers',
                onPressed: () {
                  setState(() {
                    _showLayerFiltersBar = !_showLayerFiltersBar;
                  });
                },
                backgroundColor: vm.hasSecondaryCriticalEventsEnabled
                    ? const Color(0xFF4A148C)
                    : Colors.white,
                foregroundColor: vm.hasSecondaryCriticalEventsEnabled
                    ? Colors.white
                    : Colors.black87,
                icon: const Icon(Icons.layers_rounded),
                label: Text(
                  vm.hasSecondaryCriticalEventsEnabled
                      ? 'Capas (${vm.enabledEventTypes.length})'
                      : 'Solo Accidentes',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
        );
      },
    );
  }
}

/// Splash Screen del mismo color del ícono (#FF5252), con "Waze Emergencias"
/// centrado en el tercio superior, el ícono en el centro (máximo 1/3 del lado
/// angosto de la pantalla según orientación) y la versión centrada en el tercio inferior.
class _WazeSplashScreen extends StatelessWidget {
  const _WazeSplashScreen({
    required this.versionLabel,
  });

  final String versionLabel;

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.sizeOf(context);
    final double maxIconDimension = screenSize.shortestSide / 3.0;

    return Scaffold(
      backgroundColor: const Color(0xFFFF5252),
      body: SafeArea(
        child: SizedBox.expand(
          child: Column(
            children: [
              // Tercio superior: "Waze Emergencias" centrado
              const Expanded(
                flex: 1,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      'Waze Emergencias',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ),
              // Tercio central: Ícono en el centro (no más grande que 1/3 del lado angosto)
              Expanded(
                flex: 1,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: maxIconDimension,
                      maxHeight: maxIconDimension,
                    ),
                    child: SizedBox(
                      width: maxIconDimension,
                      height: maxIconDimension,
                      child: const FittedBox(
                        fit: BoxFit.contain,
                        child: Icon(
                          Icons.emergency_share_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Tercio inferior: Número de versión centrado
              Expanded(
                flex: 1,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      versionLabel,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pin distintivo en el mapa para la unidad de emergencia / dispositivo actual.
class _EmergencyUnitPin extends StatelessWidget {
  const _EmergencyUnitPin();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Halo exterior translúcido
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF0099FF).withValues(alpha: 0.22),
            border: Border.all(
              color: const Color(0xFF0099FF).withValues(alpha: 0.55),
              width: 1.5,
            ),
          ),
        ),
        // Pin central de la unidad
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF0066CC),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.navigation_rounded,
            color: Colors.white,
            size: 18,
          ),
        ),
      ],
    );
  }
}

/// Marcador visual de un accidente o incidente crítico en el mapa Waze.
class _IncidentMapMarker extends StatelessWidget {
  const _IncidentMapMarker({
    required this.event,
    required this.isSelected,
  });

  final WazeEvent event;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final Color color = WazeMapStyles.colorForEvent(event);
    final bool isMajor = event.isMajorAccident;

    return AnimatedScale(
      scale: isSelected ? 1.18 : 1.0,
      duration: const Duration(milliseconds: 180),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (isMajor)
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.28),
              ),
            ),
          Container(
            width: isMajor ? 42 : 36,
            height: isMajor ? 42 : 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(
                color: Colors.white,
                width: isSelected ? 3.5 : 2.5,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black45,
                  blurRadius: 6,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              event.type.emoji,
              style: TextStyle(fontSize: isMajor ? 20 : 17),
            ),
          ),
        ],
      ),
    );
  }
}
