import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../data/repositories/waze_feed_repository.dart';
import '../../../../data/services/location_service.dart';
import '../../../../domain/models/waze_event.dart';
import '../../../../domain/models/waze_tile_region.dart';

/// ViewModel que gestiona el estado del mapa de emergencias, ubicación GPS,
/// polling del feed de Waze Partner Hub, ciclo de vida en primer/segundo plano
/// y filtros de incidentes.
class EmergencyMapViewModel extends ChangeNotifier {
  EmergencyMapViewModel({
    required WazeFeedRepository feedRepository,
    required LocationService locationService,
    Future<void> Function()? onCloseAppOverride,
  })  : _feedRepository = feedRepository,
        _locationService = locationService,
        _onCloseAppOverride = onCloseAppOverride;

  /// Cantidad máxima de intentos de refresco en segundo plano antes de cerrar la app.
  static const int maxBackgroundFeedAttempts = 3;

  static const MethodChannel _appControlChannel =
      MethodChannel('cl.emergencias.waze/app_control');

  final WazeFeedRepository _feedRepository;
  final LocationService _locationService;
  final Future<void> Function()? _onCloseAppOverride;

  Timer? _pollingTimer;
  StreamSubscription<DeviceLocationResult>? _locationSubscription;

  // Control de ejecución en primer/segundo plano
  bool _isInForeground = true;
  bool get isInForeground => _isInForeground;

  int _backgroundFeedAttempts = 0;
  int get backgroundFeedAttempts => _backgroundFeedAttempts;

  DateTime? _backgroundedAt;

  // Información de versión y build de la aplicación
  String _appVersion = '1.2.1';
  String get appVersion => _appVersion;

  String _appBuildNumber = '5';
  String get appBuildNumber => _appBuildNumber;

  /// Etiqueta corta para barra de estado (ej. `v1.2.0+4`).
  String get appShortVersionLabel => 'v$_appVersion+$_appBuildNumber';

  /// Etiqueta completa para pantalla de opciones y splash (ej. `Versión 1.2.0 (Build 4)`).
  String get appFullVersionLabel =>
      'Versión $_appVersion (Build $_appBuildNumber)';

  // Estado de ubicación del dispositivo (por defecto en Santiago, Chile)
  LatLng _deviceLocation = LocationService.defaultChileCenter;
  LatLng get deviceLocation => _deviceLocation;

  bool _isRealGps = false;
  bool get isRealGps => _isRealGps;

  double? _deviceHeading;
  double? get deviceHeading => _deviceHeading;

  String? _locationStatusMessage;
  String? get locationStatusMessage => _locationStatusMessage;

  // Servidor de teselas de Waze (selección automática según ubicación o manual)
  WazeTileRegion? _manualRegionOverride;
  WazeTileRegion? get manualRegionOverride => _manualRegionOverride;

  WazeTileRegion get activeTileRegion =>
      _manualRegionOverride ?? WazeTileRegion.fromCoordinates(_deviceLocation);

  // Configuración del Feed de Waze Partner Hub (debe ser ingresada en Configuración)
  String _feedUrl = '';
  String get feedUrl => _feedUrl;

  /// Indica si el usuario ya ingresó una URL de feed en la configuración.
  bool get hasConfiguredFeedUrl => _feedUrl.trim().isNotEmpty;

  int _minReliability = 0;
  int get minReliability => _minReliability;

  int _refreshIntervalMinutes = WazeFeedRepository.minRefreshIntervalMinutes;
  int get refreshIntervalMinutes => _refreshIntervalMinutes;

  /// Intervalo de actualización configurado por el usuario (mínimo 2 minutos).
  Duration get pollingInterval => Duration(minutes: _refreshIntervalMinutes);

  // Estado de carga y snapshot del feed
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _fatalError;
  String? get fatalError => _fatalError;

  WazeFeedSnapshot? _snapshot;
  WazeFeedSnapshot? get snapshot => _snapshot;

  // Filtros de capas en el mapa:
  // Por requerimiento del usuario, Accidentes está activo por defecto y los demás
  // eventos críticos son opcionales mediante el botón flotante / barra de filtros.
  final Set<WazeEventType> _enabledEventTypes = {
    WazeEventType.accident,
  };
  Set<WazeEventType> get enabledEventTypes =>
      Set.unmodifiable(_enabledEventTypes);

  /// Inicializa metadatos de versión, ubicación GPS, preferencias guardadas y polling periódico.
  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      if (packageInfo.version.isNotEmpty) {
        _appVersion = packageInfo.version;
      }
      if (packageInfo.buildNumber.isNotEmpty) {
        _appBuildNumber = packageInfo.buildNumber;
      }
    } catch (_) {
      // Mantiene valores por defecto si el canal nativo no está disponible en tests
    }

    _feedUrl = await _feedRepository.loadConfiguredFeedUrl();
    _minReliability = await _feedRepository.loadMinReliability();
    _refreshIntervalMinutes =
        await _feedRepository.loadRefreshIntervalMinutes();

    // Obtener ubicación inicial del dispositivo
    final locResult = await _locationService.getCurrentLocation();
    _deviceLocation = locResult.coordinates;
    _isRealGps = locResult.isRealGps;
    _deviceHeading = locResult.heading;
    _locationStatusMessage = locResult.statusMessage;
    notifyListeners();

    // Suscribirse a cambios de ubicación en vivo
    _locationSubscription?.cancel();
    _locationSubscription = _locationService.watchLocation().listen((update) {
      _deviceLocation = update.coordinates;
      _isRealGps = update.isRealGps;
      _deviceHeading = update.heading;
      _locationStatusMessage = null;
      notifyListeners();
    });

    // Consultar el feed inmediatamente y programar polling según los minutos configurados
    await refreshFeed();
    _startPollingTimer();
  }

  void _startPollingTimer() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(pollingInterval, (_) {
      onPollingTick();
    });
  }

  /// Ejecuta un ciclo del temporizador de refresco. Si la app no está en primer plano,
  /// contabiliza el intento sin gastar datos y al 3.er intento cierra la aplicación.
  @visibleForTesting
  Future<void> onPollingTick() async {
    if (!_isInForeground) {
      _backgroundFeedAttempts++;
      final bool elapsedThreeCycles = _backgroundedAt != null &&
          DateTime.now().difference(_backgroundedAt!) >=
              pollingInterval * maxBackgroundFeedAttempts;
      if (_backgroundFeedAttempts >= maxBackgroundFeedAttempts ||
          elapsedThreeCycles) {
        await closeApplication();
      }
      return;
    }

    _backgroundFeedAttempts = 0;
    await refreshFeed(silent: true);
  }

  /// Actualiza el estado de primer/segundo plano reportado por el sistema operativo.
  void handleAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isInForeground = true;
      _backgroundFeedAttempts = 0;
      _backgroundedAt = null;
      if (_locationSubscription != null && _locationSubscription!.isPaused) {
        _locationSubscription!.resume();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (_isInForeground) {
        _isInForeground = false;
        _backgroundedAt = DateTime.now();
        if (_locationSubscription != null && !_locationSubscription!.isPaused) {
          _locationSubscription!.pause();
        }
      }
    }
  }

  /// Detiene temporizadores y GPS y solicita al sistema operativo cerrar la app por completo.
  Future<void> closeApplication() async {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    await _locationSubscription?.cancel();
    _locationSubscription = null;

    if (_onCloseAppOverride != null) {
      await _onCloseAppOverride();
      return;
    }

    try {
      await _appControlChannel.invokeMethod<void>('closeApp');
    } catch (_) {
      await SystemNavigator.pop();
    }
  }

  /// Actualiza la ubicación actual solicitando una lectura fresca al GPS.
  Future<LatLng> refreshDeviceLocation() async {
    final locResult = await _locationService.getCurrentLocation();
    _deviceLocation = locResult.coordinates;
    _isRealGps = locResult.isRealGps;
    _deviceHeading = locResult.heading;
    _locationStatusMessage = locResult.statusMessage;
    notifyListeners();
    return _deviceLocation;
  }

  /// Consulta el feed de Waze Partner Hub ahora mismo.
  Future<void> refreshFeed({bool silent = false}) async {
    if (_feedUrl.trim().isEmpty) {
      _snapshot = null;
      _isLoading = false;
      _fatalError =
          'No hay una URL de feed configurada. Abre Configuración (⚙️) para ingresarla.';
      notifyListeners();
      return;
    }

    if (!silent) {
      _isLoading = true;
      _fatalError = null;
      notifyListeners();
    }

    try {
      _snapshot = await _feedRepository.fetchNormalizedFeed(
        feedUrl: _feedUrl,
        referenceLocation: _deviceLocation,
        minReliability: _minReliability,
      );
      _fatalError = null;
    } catch (e) {
      _fatalError = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Actualiza la configuración del feed, confiabilidad mínima, minutos de refresco y región.
  Future<void> updateConfiguration({
    required String newFeedUrl,
    required int newMinReliability,
    required int newRefreshIntervalMinutes,
    required WazeTileRegion? regionOverride,
  }) async {
    _feedUrl = newFeedUrl.trim();
    _minReliability = newMinReliability.clamp(0, 10);
    _refreshIntervalMinutes = newRefreshIntervalMinutes.clamp(
      WazeFeedRepository.minRefreshIntervalMinutes,
      WazeFeedRepository.maxRefreshIntervalMinutes,
    );
    _manualRegionOverride = regionOverride;

    await _feedRepository.saveConfiguredFeedUrl(_feedUrl);
    await _feedRepository.saveMinReliability(_minReliability);
    await _feedRepository.saveRefreshIntervalMinutes(_refreshIntervalMinutes);

    _startPollingTimer();
    await refreshFeed();
  }

  /// Activa o desactiva la visualización de un tipo de evento en el mapa.
  void toggleEventType(WazeEventType type) {
    if (_enabledEventTypes.contains(type)) {
      // Siempre mantener al menos Accidentes si se intenta apagar todo, o permitir apagar
      _enabledEventTypes.remove(type);
    } else {
      _enabledEventTypes.add(type);
    }
    notifyListeners();
  }

  /// Activa o desactiva todos los eventos críticos secundarios (Cortes, Peligros, Atascos).
  void toggleAllCriticalEvents(bool enableAll) {
    if (enableAll) {
      _enabledEventTypes.addAll({
        WazeEventType.accident,
        WazeEventType.roadClosure,
        WazeEventType.hazard,
        WazeEventType.trafficJam,
      });
    } else {
      _enabledEventTypes
        ..clear()
        ..add(WazeEventType.accident);
    }
    notifyListeners();
  }

  /// Indica si hay otros eventos críticos habilitados además de Accidentes.
  bool get hasSecondaryCriticalEventsEnabled =>
      _enabledEventTypes.length > 1 ||
      !_enabledEventTypes.contains(WazeEventType.accident);

  /// Lista de eventos filtrados según las capas activas, ordenados para dibujarse.
  List<WazeEvent> get visibleEvents {
    final all = _snapshot?.events ?? const <WazeEvent>[];
    return all
        .where((e) => _enabledEventTypes.contains(e.type))
        .toList(growable: false);
  }

  /// Polilíneas visibles (Atascos / Cortes con geometría), ordenadas por `level`
  /// ascendente según la regla de capas de `waze-map` para que los atascos severos
  /// se dibujen encima de los leves.
  List<WazeEvent> get visiblePolylineEvents {
    final polylines = visibleEvents
        .where((e) => e.coordinates.length >= 2)
        .toList();
    polylines.sort((a, b) => a.level.compareTo(b.level));
    return polylines;
  }

  /// Marcadores puntuales visibles en el mapa.
  List<WazeEvent> get visiblePointEvents {
    return visibleEvents
        .where((e) => e.location != null)
        .toList(growable: false);
  }

  /// Calcula la distancia en metros desde la ubicación del dispositivo hasta [target].
  double distanceFromDeviceMeters(LatLng target) {
    const Distance distance = Distance();
    return distance.as(LengthUnit.Meter, _deviceLocation, target);
  }

  /// Abre la aplicación nativa de Waze (o el enlace universal de Waze) para navegar
  /// directamente hacia las coordenadas del accidente/incidente.
  Future<bool> navigateWithWaze(LatLng destination) async {
    final lat = destination.latitude.toStringAsFixed(6);
    final lng = destination.longitude.toStringAsFixed(6);

    // 1. Intentar esquema nativo `waze://`
    final Uri nativeWazeUri =
        Uri.parse('waze://?ll=$lat,$lng&navigate=yes');
    try {
      final bool launchedNative = await launchUrl(
        nativeWazeUri,
        mode: LaunchMode.externalApplication,
      );
      if (launchedNative) return true;
    } catch (_) {
      // Continuar con el fallback universal HTTPS
    }

    // 2. Fallback al Universal Link oficial de Waze (`https://waze.com/ul`)
    final Uri universalWazeUri =
        Uri.parse('https://waze.com/ul?ll=$lat,$lng&navigate=yes');
    return launchUrl(
      universalWazeUri,
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _locationSubscription?.cancel();
    super.dispose();
  }
}
