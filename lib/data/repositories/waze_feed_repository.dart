import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/waze_event.dart';
import '../models/waze_feed_api_model.dart';
import '../services/waze_partner_api_service.dart';

/// Repositorio que actúa como única fuente de verdad para el feed de Waze Partner Hub.
///
/// Implementa las 7 reglas de normalización y el contrato de polling de `waze-partner-api`:
/// 1. Colecciones faltantes inicializadas en `[]`.
/// 2. UUIDs normalizados a `String`.
/// 3. Conversión de coordenadas `{x: lng, y: lat}` a `LatLng(lat, lng)` al parsear.
/// 4. Clasificación por `type` y `subtype` (`ACCIDENT_MAJOR` -> crítico).
/// 5. Fusión de `jams` bloqueados con su alerta `ROAD_CLOSED` vía `blockingAlertUuid`.
/// 6. Formateo limpio de subtipos.
/// 7. Conservación del último payload válido (`isStale = true`) en caso de fallo de red.
class WazeFeedRepository {
  WazeFeedRepository({required WazePartnerApiService apiService})
      : _apiService = apiService;

  final WazePartnerApiService _apiService;

  static const String _prefKeyFeedUrl = 'waze_partner_feed_url';
  static const String _prefKeyMinReliability = 'waze_min_reliability';
  static const String _prefKeyRefreshIntervalMinutes =
      'waze_refresh_interval_minutes';

  /// Mínimo permitido para el intervalo de refresco automático (2 minutos).
  static const int minRefreshIntervalMinutes = 2;

  /// Máximo permitido en el selector de opciones (30 minutos).
  static const int maxRefreshIntervalMinutes = 30;

  WazeFeedSnapshot? _lastGoodSnapshot;

  /// Carga la URL configurada por el usuario (vacío si aún no se ha ingresado en Configuración).
  Future<String> loadConfiguredFeedUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(_prefKeyFeedUrl) ?? '').trim();
  }

  /// Guarda la URL del feed de Waze Partner Hub.
  Future<void> saveConfiguredFeedUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyFeedUrl, url.trim());
  }

  /// Carga el umbral mínimo de confiabilidad (`reliability`, 0 a 10).
  Future<int> loadMinReliability() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_prefKeyMinReliability) ?? 0;
  }

  /// Guarda el umbral mínimo de confiabilidad.
  Future<void> saveMinReliability(int minReliability) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefKeyMinReliability, minReliability.clamp(0, 10));
  }

  /// Carga la cantidad de minutos para el refresco automático (mínimo 2 minutos).
  Future<int> loadRefreshIntervalMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    final saved =
        prefs.getInt(_prefKeyRefreshIntervalMinutes) ?? minRefreshIntervalMinutes;
    return saved < minRefreshIntervalMinutes
        ? minRefreshIntervalMinutes
        : saved;
  }

  /// Guarda la cantidad de minutos para el refresco automático (mínimo 2 minutos).
  Future<void> saveRefreshIntervalMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    final clamped = minutes.clamp(
      minRefreshIntervalMinutes,
      maxRefreshIntervalMinutes,
    );
    await prefs.setInt(_prefKeyRefreshIntervalMinutes, clamped);
  }

  /// Consulta el feed, normaliza los eventos y maneja fallos preservando el último
  /// estado válido (`isStale = true`) para no mostrar un mapa vacío por error.
  Future<WazeFeedSnapshot> fetchNormalizedFeed({
    required String feedUrl,
    required LatLng referenceLocation,
    int minReliability = 0,
  }) async {
    try {
      final WazeFeedApiModel apiFeed = await _apiService.fetchFeed(
        feedUrl: feedUrl,
        referenceLocation: referenceLocation,
      );

      final String newFingerprint = _computeFingerprint(apiFeed);

      // Si el fingerprint no cambió y ya tenemos un snapshot válido,
      // actualizamos solo la marca de tiempo de verificación.
      if (_lastGoodSnapshot != null &&
          _lastGoodSnapshot!.fingerprint == newFingerprint) {
        _lastGoodSnapshot = _lastGoodSnapshot!.copyWith(
          fetchedAt: DateTime.now(),
          isStale: false,
          errorMessage: null,
        );
        return _lastGoodSnapshot!;
      }

      final WazeFeedSnapshot snapshot = normalizeApiFeed(
        apiFeed,
        minReliability: minReliability,
        isDemoData: false,
        fingerprint: newFingerprint,
      );

      _lastGoodSnapshot = snapshot;
      return snapshot;
    } catch (e) {
      // Regla de seguridad de `waze-partner-api`:
      // En caso de error/timeout, conservar los últimos datos válidos y marcar `isStale: true`.
      if (_lastGoodSnapshot != null) {
        return _lastGoodSnapshot!.copyWith(
          isStale: true,
          errorMessage: e.toString(),
        );
      }
      rethrow;
    }
  }

  /// Calcula la huella estable `(uuid, pubMillis)` para detectar cambios reales en el feed.
  String _computeFingerprint(WazeFeedApiModel feed) {
    final parts = <String>[
      for (final a in feed.alerts) 'a${a.uuid}:${a.pubMillis ?? 0}',
      for (final j in feed.jams) 'j${j.uuid}:${j.pubMillis ?? 0}',
      for (final i in feed.irregularities)
        'i${i.id}:${i.updateDateMillis ?? 0}',
    ]..sort();
    return parts.join('|');
  }

  /// Normaliza un `WazeFeedApiModel` en un `WazeFeedSnapshot` siguiendo `waze-partner-api`.
  WazeFeedSnapshot normalizeApiFeed(
    WazeFeedApiModel feed, {
    int minReliability = 0,
    bool isDemoData = false,
    String? fingerprint,
  }) {
    final List<WazeEvent> events = [];
    final Map<String, int> closureIndexByAlertUuid = {};

    // 1. Procesar `alerts[]`
    for (final a in feed.alerts) {
      final classification = _classifyAlert(a.type, a.subtype);
      if (classification == null) continue; // Ej. CHIT_CHAT se descarta
      if (a.reliability < minReliability) continue;

      final (WazeEventType type, WazeEventSeverity severity, int level) =
          classification;

      final LatLng? loc =
          a.location != null ? LatLng(a.location!.y, a.location!.x) : null;

      final String prettySub = _formatSubtype(a.subtype, a.type);
      final String roadLabel =
          a.street.isNotEmpty ? a.street : (a.city.isNotEmpty ? a.city : 'Vía sin nombre');

      final subtitleParts = <String>[
        if (prettySub.isNotEmpty) prettySub,
        if (a.city.isNotEmpty) a.city,
        if (a.reportDescription.isNotEmpty) a.reportDescription,
      ];

      final event = WazeEvent(
        id: 'alert_${a.uuid}',
        uuid: a.uuid,
        type: type,
        rawType: a.type,
        rawSubtype: a.subtype,
        prettySubtype: prettySub,
        severity: severity,
        level: level,
        title: '${_titleForAlert(type, a.subtype)}: $roadLabel',
        subtitle: subtitleParts.join(' • '),
        reportedAtMillis: a.pubMillis,
        location: loc,
        coordinates: const [],
        lengthMeters: 0,
        delaySeconds: 0,
        speedKmh: null,
        street: a.street,
        city: a.city,
        country: a.country,
        reliability: a.reliability,
        confidence: a.confidence,
        reportRating: a.reportRating,
        thumbsUp: a.nThumbsUp,
        reportDescription: a.reportDescription,
        reportByMunicipalityUser:
            a.reportByMunicipalityUser.toLowerCase() == 'true',
        headingDeg: a.magvar,
      );

      if (type == WazeEventType.roadClosure) {
        closureIndexByAlertUuid[a.uuid] = events.length;
      }
      events.appendOrAdd(event);
    }

    // 2. Procesar `jams[]`
    for (final j in feed.jams) {
      final int level = j.level;
      final int delay = math.max(0, j.delay);
      final bool isClosed = level == 5 ||
          j.delay == -1 ||
          (j.blockingAlertUuid != null && j.blockingAlertUuid!.isNotEmpty);

      final List<LatLng> coords =
          j.line.map((p) => LatLng(p.y, p.x)).toList(growable: false);

      final LatLng? midpoint =
          coords.isNotEmpty ? coords[coords.length ~/ 2] : null;

      // Si este jam fue causado por un alert ROAD_CLOSED, vinculamos la geometría
      // a la alerta original y evitamos duplicar el marcador de cierre.
      if (j.blockingAlertUuid != null &&
          closureIndexByAlertUuid.containsKey(j.blockingAlertUuid)) {
        final int idx = closureIndexByAlertUuid[j.blockingAlertUuid]!;
        final WazeEvent cause = events[idx];
        events[idx] = WazeEvent(
          id: cause.id,
          uuid: cause.uuid,
          type: cause.type,
          rawType: cause.rawType,
          rawSubtype: cause.rawSubtype,
          prettySubtype: cause.prettySubtype,
          severity: cause.severity,
          level: cause.level,
          title: cause.title,
          subtitle: cause.subtitle,
          reportedAtMillis: cause.reportedAtMillis,
          location: cause.location ?? midpoint,
          coordinates: cause.coordinates.isEmpty ? coords : cause.coordinates,
          lengthMeters:
              cause.lengthMeters == 0 ? j.length : cause.lengthMeters,
          delaySeconds: delay,
          speedKmh: j.speedKmh,
          street: cause.street.isNotEmpty ? cause.street : j.street,
          city: cause.city.isNotEmpty ? cause.city : j.city,
          country: cause.country.isNotEmpty ? cause.country : j.country,
          reliability: cause.reliability,
          confidence: cause.confidence,
          reportRating: cause.reportRating,
          thumbsUp: cause.thumbsUp,
          reportDescription: cause.reportDescription,
          reportByMunicipalityUser: cause.reportByMunicipalityUser,
          headingDeg: cause.headingDeg,
          linkedJamId: 'jam_${j.uuid}',
        );
        continue;
      }

      final WazeEventType type =
          isClosed ? WazeEventType.roadClosure : WazeEventType.trafficJam;
      final WazeEventSeverity severity =
          isClosed ? WazeEventSeverity.closed : _severityForJamLevel(level);
      final String roadLabel =
          j.street.isNotEmpty ? j.street : 'Tramo sin nombre';

      final String subtitle = isClosed
          ? [
              if (j.city.isNotEmpty) j.city,
              '${j.length} m bloqueados',
            ].join(' • ')
          : [
              if (j.city.isNotEmpty) j.city,
              '${j.length} m',
              '+${delay ~/ 60} min',
              '${j.speedKmh.toStringAsFixed(0)} km/h',
            ].join(' • ');

      events.add(
        WazeEvent(
          id: 'jam_${j.uuid}',
          uuid: j.uuid,
          type: type,
          rawType: isClosed ? 'ROAD_CLOSED' : 'JAM',
          rawSubtype: 'LEVEL_$level',
          prettySubtype: isClosed ? 'Vía Bloqueada' : _jamLevelName(level),
          severity: severity,
          level: isClosed ? 5 : level,
          title:
              '${isClosed ? 'Corte de Ruta' : _jamLevelName(level)}: $roadLabel',
          subtitle: subtitle,
          reportedAtMillis: j.pubMillis,
          location: midpoint,
          coordinates: coords,
          lengthMeters: j.length,
          delaySeconds: delay,
          speedKmh: j.speedKmh,
          street: j.street,
          city: j.city,
          country: j.country,
          reliability: 10,
          confidence: 10,
          reportRating: 5,
          thumbsUp: 0,
          reportDescription: '',
          reportByMunicipalityUser: false,
          headingDeg: null,
          blockingAlertId: j.blockingAlertUuid != null
              ? 'alert_${j.blockingAlertUuid}'
              : null,
        ),
      );
    }

    // 3. Procesar `irregularities[]`
    for (final i in feed.irregularities) {
      final List<LatLng> coords =
          i.line.map((p) => LatLng(p.y, p.x)).toList(growable: false);
      final LatLng? midpoint =
          coords.isNotEmpty ? coords[coords.length ~/ 2] : null;
      final String roadLabel =
          i.street.isNotEmpty ? i.street : 'Tramo sin nombre';

      events.add(
        WazeEvent(
          id: 'irr_${i.id}',
          uuid: i.id,
          type: WazeEventType.irregularity,
          rawType: 'IRREGULARITY',
          rawSubtype: '',
          prettySubtype: 'Tráfico Inusual',
          severity: WazeEventSeverity.heavy,
          level: i.jamLevel,
          title: 'Tráfico Inusual: $roadLabel',
          subtitle: [
            if (i.city.isNotEmpty) i.city,
            '${i.speed.toStringAsFixed(0)} vs ${i.regularSpeed.toStringAsFixed(0)} km/h',
            '+${i.delaySeconds ~/ 60} min',
          ].join(' • '),
          reportedAtMillis: i.updateDateMillis,
          location: midpoint,
          coordinates: coords,
          lengthMeters: i.length,
          delaySeconds: i.delaySeconds,
          speedKmh: i.speed,
          street: i.street,
          city: i.city,
          country: i.country,
          reliability: 10,
          confidence: 10,
          reportRating: 5,
          thumbsUp: 0,
          reportDescription: '',
          reportByMunicipalityUser: false,
          headingDeg: null,
        ),
      );
    }

    // 4. Ordenar según prioridad operativa de `waze-partner-api`
    events.sort((a, b) {
      final int pCmp = a.type.priority.compareTo(b.type.priority);
      if (pCmp != 0) return pCmp;
      final int lCmp = b.level.compareTo(a.level);
      if (lCmp != 0) return lCmp;
      final int dCmp = b.delaySeconds.compareTo(a.delaySeconds);
      if (dCmp != 0) return dCmp;
      return (b.reportedAtMillis ?? 0).compareTo(a.reportedAtMillis ?? 0);
    });

    // 5. Contabilizar por tipo y calcular bounding box del feed
    final Map<WazeEventType, int> counts = {
      for (final t in WazeEventType.values) t: 0,
    };
    double? minLat, maxLat, minLng, maxLng;

    void includePoint(LatLng p) {
      minLat = minLat == null ? p.latitude : math.min(minLat!, p.latitude);
      maxLat = maxLat == null ? p.latitude : math.max(maxLat!, p.latitude);
      minLng = minLng == null ? p.longitude : math.min(minLng!, p.longitude);
      maxLng = maxLng == null ? p.longitude : math.max(maxLng!, p.longitude);
    }

    for (final ev in events) {
      counts[ev.type] = (counts[ev.type] ?? 0) + 1;
      if (ev.location != null) includePoint(ev.location!);
      for (final c in ev.coordinates) {
        includePoint(c);
      }
    }

    return WazeFeedSnapshot(
      events: List.unmodifiable(events),
      countsByType: Map.unmodifiable(counts),
      fetchedAt: DateTime.now(),
      fingerprint: fingerprint ?? _computeFingerprint(feed),
      isStale: false,
      isDemoData: isDemoData,
      bboxSouthWest:
          (minLat != null && minLng != null) ? LatLng(minLat!, minLng!) : null,
      bboxNorthEast:
          (maxLat != null && maxLng != null) ? LatLng(maxLat!, maxLng!) : null,
    );
  }

  (WazeEventType, WazeEventSeverity, int)? _classifyAlert(
    String type,
    String subtype,
  ) {
    switch (type) {
      case 'ROAD_CLOSED':
        return (WazeEventType.roadClosure, WazeEventSeverity.closed, 5);
      case 'ACCIDENT':
        final isMajor = subtype == 'ACCIDENT_MAJOR';
        return (
          WazeEventType.accident,
          isMajor ? WazeEventSeverity.critical : WazeEventSeverity.heavy,
          4,
        );
      case 'POLICE':
        return (WazeEventType.police, WazeEventSeverity.moderate, 2);
      case 'JAM':
        final int lvl = switch (subtype) {
          'JAM_LIGHT_TRAFFIC' => 1,
          'JAM_MODERATE_TRAFFIC' => 2,
          'JAM_HEAVY_TRAFFIC' => 3,
          'JAM_STAND_STILL_TRAFFIC' => 4,
          _ => 3,
        };
        return (WazeEventType.trafficJam, _severityForJamLevel(lvl), lvl);
      case 'CHIT_CHAT':
        return null;
      default:
        return (WazeEventType.hazard, WazeEventSeverity.heavy, 3);
    }
  }

  WazeEventSeverity _severityForJamLevel(int level) {
    return switch (level) {
      1 => WazeEventSeverity.low,
      2 => WazeEventSeverity.moderate,
      3 => WazeEventSeverity.heavy,
      4 => WazeEventSeverity.critical,
      5 => WazeEventSeverity.closed,
      _ => WazeEventSeverity.moderate,
    };
  }

  String _jamLevelName(int level) {
    return switch (level) {
      1 => 'Tráfico Ligero',
      2 => 'Tráfico Moderado',
      3 => 'Tráfico Pesado',
      4 => 'Tráfico Detenido',
      5 => 'Vía Bloqueada',
      _ => 'Congestión',
    };
  }

  String _titleForAlert(WazeEventType type, String subtype) {
    if (type == WazeEventType.accident) {
      if (subtype == 'ACCIDENT_MAJOR') return 'Accidente Grave';
      if (subtype == 'ACCIDENT_MINOR') return 'Accidente Leve';
      return 'Accidente';
    }
    return type.label;
  }

  String _formatSubtype(String subtype, String type) {
    if (subtype.isEmpty) return '';
    const translations = <String, String>{
      'ACCIDENT_MAJOR': 'Accidente Grave',
      'ACCIDENT_MINOR': 'Accidente Leve',
      'ROAD_CLOSED_HAZARD': 'Cierre por Peligro',
      'ROAD_CLOSED_CONSTRUCTION': 'Cierre por Obras',
      'ROAD_CLOSED_EVENT': 'Cierre por Evento',
      'HAZARD_ON_ROAD': 'Peligro en la Calzada',
      'HAZARD_ON_ROAD_LANE_CLOSED': 'Pista Cerrada',
      'HAZARD_ON_ROAD_POT_HOLE': 'Bache en la Vía',
      'HAZARD_ON_ROAD_OBJECT': 'Objeto en la Vía',
      'HAZARD_ON_ROAD_CAR_STOPPED': 'Vehículo Detenido en Pista',
      'HAZARD_ON_ROAD_CONSTRUCTION': 'Obras en la Vía',
      'HAZARD_ON_ROAD_TRAFFIC_LIGHT_FAULT': 'Semáforo Apagado / Falla',
      'HAZARD_ON_SHOULDER_CAR_STOPPED': 'Vehículo en la Berma',
      'HAZARD_WEATHER_FLOOD': 'Inundación / Anegamiento',
      'HAZARD_WEATHER_FOG': 'Neblina Densa',
      'HAZARD_WEATHER_HEAVY_RAIN': 'Lluvia Intensa',
      'POLICE_VISIBLE': 'Control Policial',
      'POLICE_HIDING': 'Control Policial',
    };
    if (translations.containsKey(subtype)) {
      return translations[subtype]!;
    }
    final stripped = subtype.startsWith('${type}_')
        ? subtype.substring(type.length + 1)
        : subtype;
    return stripped
        .replaceAll('_', ' ')
        .toLowerCase()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }
}

extension on List<WazeEvent> {
  void appendOrAdd(WazeEvent event) => add(event);
}
