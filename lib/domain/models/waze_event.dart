import 'package:latlong2/latlong.dart';

/// Tipos normalizados de eventos del Waze Partner Hub según `waze-partner-api`.
enum WazeEventType {
  accident(
    id: 'accident',
    label: 'Accidente',
    pluralLabel: 'Accidentes',
    emoji: '💥',
    priority: 1,
  ),
  roadClosure(
    id: 'road_closure',
    label: 'Calle Cerrada',
    pluralLabel: 'Cortes de Ruta',
    emoji: '🚧',
    priority: 0,
  ),
  hazard(
    id: 'hazard',
    label: 'Peligro en la Vía',
    pluralLabel: 'Peligros',
    emoji: '⚠️',
    priority: 4,
  ),
  trafficJam(
    id: 'traffic_jam',
    label: 'Atasco / Congestión',
    pluralLabel: 'Atascos',
    emoji: '🚗',
    priority: 3,
  ),
  irregularity(
    id: 'irregularity',
    label: 'Tráfico Inusual',
    pluralLabel: 'Irregularidades',
    emoji: '📈',
    priority: 2,
  ),
  police(
    id: 'police',
    label: 'Control Policial',
    pluralLabel: 'Policía',
    emoji: '👮',
    priority: 5,
  );

  const WazeEventType({
    required this.id,
    required this.label,
    required this.pluralLabel,
    required this.emoji,
    required this.priority,
  });

  final String id;
  final String label;
  final String pluralLabel;
  final String emoji;
  final int priority;
}

/// Niveles de severidad normalizados para priorización visual de emergencias.
enum WazeEventSeverity {
  low('Leve'),
  moderate('Moderado'),
  heavy('Importante'),
  critical('Crítico / Grave'),
  closed('Vía Cerrada');

  const WazeEventSeverity(this.label);
  final String label;
}

/// Modelo de dominio inmutable para un incidente o evento de tráfico en Waze.
class WazeEvent {
  const WazeEvent({
    required this.id,
    required this.uuid,
    required this.type,
    required this.rawType,
    required this.rawSubtype,
    required this.prettySubtype,
    required this.severity,
    required this.level,
    required this.title,
    required this.subtitle,
    required this.reportedAtMillis,
    required this.location,
    required this.coordinates,
    required this.lengthMeters,
    required this.delaySeconds,
    required this.speedKmh,
    required this.street,
    required this.city,
    required this.country,
    required this.reliability,
    required this.confidence,
    required this.reportRating,
    required this.thumbsUp,
    required this.reportDescription,
    required this.reportByMunicipalityUser,
    required this.headingDeg,
    this.blockingAlertId,
    this.linkedJamId,
  });

  /// Identificador único con prefijo (`alert_{uuid}`, `jam_{uuid}`, `irr_{id}`).
  final String id;

  /// UUID original de Waze normalizado a texto.
  final String uuid;

  /// Categoría normalizada del evento.
  final WazeEventType type;

  /// Tipo crudo reportado en el feed (`ACCIDENT`, `ROAD_CLOSED`, `HAZARD`, etc.).
  final String rawType;

  /// Subtipo crudo (`ACCIDENT_MAJOR`, `ACCIDENT_MINOR`, etc.).
  final String rawSubtype;

  /// Subtipo legible por humanos.
  final String prettySubtype;

  /// Severidad normalizada del evento.
  final WazeEventSeverity severity;

  /// Nivel numérico (1..5; 4 para accidentes, 5 para cierres).
  final int level;

  /// Título principal para mostrar en tarjetas o paneles.
  final String title;

  /// Subtítulo descriptivo con subtipo, ciudad y notas.
  final String subtitle;

  /// Timestamp de publicación en milisegundos desde época Unix (`pubMillis`).
  final int? reportedAtMillis;

  /// Coordenada puntual `[lat, lng]` (ya convertida desde `y, x` de Waze).
  final LatLng? location;

  /// Polilínea `[lat, lng]` para atascos (`jams`), cortes de ruta o irregularidades.
  final List<LatLng> coordinates;

  /// Longitud del tramo afectado en metros (para jams/cierres).
  final int lengthMeters;

  /// Demora en segundos respecto a flujo libre (0 si no aplica).
  final int delaySeconds;

  /// Velocidad promedio actual en km/h (si está disponible).
  final double? speedKmh;

  /// Nombre de la calle o vía.
  final String street;

  /// Ciudad o comuna.
  final String city;

  /// Código de país ISO-2 (ej. `CL`, `IL`).
  final String country;

  /// Confiabilidad en Waze (`0` a `10`). `>= 6` indica alta confiabilidad.
  final int reliability;

  /// Confianza basada en confirmaciones de otros usuarios (`0` a `10`).
  final int confidence;

  /// Rango del usuario que reportó (`0` a `5`).
  final int reportRating;

  /// Cantidad de "pulgares arriba" (`nThumbsUp`).
  final int thumbsUp;

  /// Descripción libre opcional ingresada en el reporte.
  final String reportDescription;

  /// Si fue reportado por un usuario municipal/partner (`"true"` en el JSON).
  final bool reportByMunicipalityUser;

  /// Dirección en grados (`magvar`, `0`–`359`) del vehículo que reportó.
  final int? headingDeg;

  /// Si es un atasco causado por una calle cerrada, el ID de la alerta madre.
  final String? blockingAlertId;

  /// Si es una alerta de calle cerrada asociada a un jam, el ID del jam.
  final String? linkedJamId;

  /// Indica si se trata de un accidente mayor (`ACCIDENT_MAJOR`).
  bool get isMajorAccident =>
      type == WazeEventType.accident && rawSubtype == 'ACCIDENT_MAJOR';

  /// Fecha/hora de publicación como `DateTime`.
  DateTime? get reportedAt => reportedAtMillis != null
      ? DateTime.fromMillisecondsSinceEpoch(reportedAtMillis!)
      : null;
}

/// Instantánea procesada del feed del Waze Partner Hub.
class WazeFeedSnapshot {
  const WazeFeedSnapshot({
    required this.events,
    required this.countsByType,
    required this.fetchedAt,
    required this.fingerprint,
    required this.isStale,
    required this.isDemoData,
    this.errorMessage,
    this.bboxSouthWest,
    this.bboxNorthEast,
  });

  final List<WazeEvent> events;
  final Map<WazeEventType, int> countsByType;
  final DateTime fetchedAt;
  final String fingerprint;
  final bool isStale;
  final bool isDemoData;
  final String? errorMessage;
  final LatLng? bboxSouthWest;
  final LatLng? bboxNorthEast;

  WazeFeedSnapshot copyWith({
    List<WazeEvent>? events,
    Map<WazeEventType, int>? countsByType,
    DateTime? fetchedAt,
    String? fingerprint,
    bool? isStale,
    bool? isDemoData,
    String? errorMessage,
    LatLng? bboxSouthWest,
    LatLng? bboxNorthEast,
  }) {
    return WazeFeedSnapshot(
      events: events ?? this.events,
      countsByType: countsByType ?? this.countsByType,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      fingerprint: fingerprint ?? this.fingerprint,
      isStale: isStale ?? this.isStale,
      isDemoData: isDemoData ?? this.isDemoData,
      errorMessage: errorMessage,
      bboxSouthWest: bboxSouthWest ?? this.bboxSouthWest,
      bboxNorthEast: bboxNorthEast ?? this.bboxNorthEast,
    );
  }
}
