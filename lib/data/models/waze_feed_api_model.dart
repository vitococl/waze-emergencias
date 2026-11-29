import 'dart:convert';

/// Función de nivel superior para parsear el JSON del feed en un Isolate (`compute`).
WazeFeedApiModel parseWazeFeedResponse(String responseBody) {
  final dynamic decoded = jsonDecode(responseBody);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException(
      'El formato del feed de Waze no es un objeto JSON válido.',
    );
  }
  return WazeFeedApiModel.fromJson(decoded);
}

int? _parseNullableInt(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

double? _parseNullableDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

/// Modelo de datos de la respuesta cruda del Waze Partner Hub (`format=1`).
///
/// Regla crítica de `waze-partner-api`: las colecciones vacías (`alerts`, `jams`,
/// `irregularities`) se omiten por completo en el JSON y deben inicializarse en `[]`.
class WazeFeedApiModel {
  const WazeFeedApiModel({
    required this.startTimeMillis,
    required this.endTimeMillis,
    required this.alerts,
    required this.jams,
    required this.irregularities,
  });

  final int? startTimeMillis;
  final int? endTimeMillis;
  final List<WazeAlertApiModel> alerts;
  final List<WazeJamApiModel> jams;
  final List<WazeIrregularityApiModel> irregularities;

  factory WazeFeedApiModel.fromJson(Map<String, dynamic> json) {
    final rawAlerts = (json['alerts'] as List<dynamic>?) ?? const <dynamic>[];
    final rawJams = (json['jams'] as List<dynamic>?) ?? const <dynamic>[];
    final rawIrregularities =
        (json['irregularities'] as List<dynamic>?) ?? const <dynamic>[];

    return WazeFeedApiModel(
      startTimeMillis: _parseNullableInt(json['startTimeMillis']),
      endTimeMillis: _parseNullableInt(json['endTimeMillis']),
      alerts: rawAlerts
          .whereType<Map<String, dynamic>>()
          .map(WazeAlertApiModel.fromJson)
          .toList(),
      jams: rawJams
          .whereType<Map<String, dynamic>>()
          .map(WazeJamApiModel.fromJson)
          .toList(),
      irregularities: rawIrregularities
          .whereType<Map<String, dynamic>>()
          .map(WazeIrregularityApiModel.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (startTimeMillis != null) 'startTimeMillis': startTimeMillis,
      if (endTimeMillis != null) 'endTimeMillis': endTimeMillis,
      'alerts': alerts.map((a) => a.toJson()).toList(),
      'jams': jams.map((j) => j.toJson()).toList(),
      'irregularities': irregularities.map((i) => i.toJson()).toList(),
    };
  }
}

/// Coordenada cruda en Waze: `x` es longitud (`lng`), `y` es latitud (`lat`).
class WazePointApiModel {
  const WazePointApiModel({
    required this.x,
    required this.y,
  });

  /// Longitud (`lng`).
  final double x;

  /// Latitud (`lat`).
  final double y;

  factory WazePointApiModel.fromJson(Map<String, dynamic> json) {
    final xVal = _parseNullableDouble(json['x']);
    final yVal = _parseNullableDouble(json['y']);
    if (xVal != null && yVal != null) {
      return WazePointApiModel(x: xVal, y: yVal);
    }
    throw const FormatException(
      'Punto Waze inválido: faltan coordenadas numéricas x/y.',
    );
  }

  Map<String, dynamic> toJson() => {'x': x, 'y': y};
}

/// Modelo API para un elemento de `alerts[]`.
class WazeAlertApiModel {
  const WazeAlertApiModel({
    required this.uuid,
    required this.type,
    required this.subtype,
    required this.pubMillis,
    required this.location,
    required this.street,
    required this.city,
    required this.country,
    required this.roadType,
    required this.reportRating,
    required this.confidence,
    required this.reliability,
    required this.nThumbsUp,
    required this.reportDescription,
    required this.reportByMunicipalityUser,
    required this.magvar,
  });

  final String uuid;
  final String type;
  final String subtype;
  final int? pubMillis;
  final WazePointApiModel? location;
  final String street;
  final String city;
  final String country;
  final int roadType;
  final int reportRating;
  final int confidence;
  final int reliability;
  final int nThumbsUp;
  final String reportDescription;
  final String reportByMunicipalityUser;
  final int? magvar;

  factory WazeAlertApiModel.fromJson(Map<String, dynamic> json) {
    WazePointApiModel? point;
    final rawLoc = json['location'];
    if (rawLoc is Map<String, dynamic> &&
        rawLoc['x'] != null &&
        rawLoc['y'] != null) {
      point = WazePointApiModel.fromJson(rawLoc);
    } else if (json['position'] is String) {
      final parts = (json['position'] as String).trim().split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        final lat = double.tryParse(parts[0]);
        final lng = double.tryParse(parts[1]);
        if (lat != null && lng != null) {
          point = WazePointApiModel(x: lng, y: lat);
        }
      }
    }

    return WazeAlertApiModel(
      uuid: '${json['uuid'] ?? ''}',
      type: (json['type'] as String?) ?? '',
      subtype: (json['subtype'] as String?) ?? '',
      pubMillis: _parseNullableInt(json['pubMillis']),
      location: point,
      street: (json['street'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      country: (json['country'] as String?) ?? '',
      roadType: _parseNullableInt(json['roadType']) ?? 1,
      reportRating: _parseNullableInt(json['reportRating']) ?? 0,
      confidence: _parseNullableInt(json['confidence']) ?? 0,
      reliability: _parseNullableInt(json['reliability']) ?? 10,
      nThumbsUp: _parseNullableInt(json['nThumbsUp']) ?? 0,
      reportDescription: (json['reportDescription'] as String?) ?? '',
      reportByMunicipalityUser:
          '${json['reportByMunicipalityUser'] ?? 'false'}',
      magvar: _parseNullableInt(json['magvar']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uuid': uuid,
      'type': type,
      'subtype': subtype,
      if (pubMillis != null) 'pubMillis': pubMillis,
      if (location != null) 'location': location!.toJson(),
      'street': street,
      'city': city,
      'country': country,
      'roadType': roadType,
      'reportRating': reportRating,
      'confidence': confidence,
      'reliability': reliability,
      'nThumbsUp': nThumbsUp,
      'reportDescription': reportDescription,
      'reportByMunicipalityUser': reportByMunicipalityUser,
      if (magvar != null) 'magvar': magvar,
    };
  }
}

/// Modelo API para un elemento de `jams[]`.
class WazeJamApiModel {
  const WazeJamApiModel({
    required this.uuid,
    required this.pubMillis,
    required this.level,
    required this.speedKmh,
    required this.length,
    required this.delay,
    required this.street,
    required this.city,
    required this.country,
    required this.line,
    this.blockingAlertUuid,
  });

  final String uuid;
  final int? pubMillis;
  final int level;
  final double speedKmh;
  final int length;
  final int delay;
  final String street;
  final String city;
  final String country;
  final List<WazePointApiModel> line;
  final String? blockingAlertUuid;

  factory WazeJamApiModel.fromJson(Map<String, dynamic> json) {
    final rawLine = (json['line'] as List<dynamic>?) ?? const <dynamic>[];
    return WazeJamApiModel(
      uuid: '${json['uuid'] ?? json['id'] ?? ''}',
      pubMillis: _parseNullableInt(json['pubMillis']),
      level: _parseNullableInt(json['level']) ?? 1,
      speedKmh: _parseNullableDouble(json['speedKMH']) ?? 0.0,
      length: _parseNullableInt(json['length']) ?? 0,
      delay: _parseNullableInt(json['delay']) ?? 0,
      street: (json['street'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      country: (json['country'] as String?) ?? '',
      line: rawLine
          .whereType<Map<String, dynamic>>()
          .where((p) => p['x'] != null && p['y'] != null)
          .map(WazePointApiModel.fromJson)
          .toList(),
      blockingAlertUuid: json['blockingAlertUuid'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uuid': uuid,
      if (pubMillis != null) 'pubMillis': pubMillis,
      'level': level,
      'speedKMH': speedKmh,
      'length': length,
      'delay': delay,
      'street': street,
      'city': city,
      'country': country,
      'line': line.map((p) => p.toJson()).toList(),
      if (blockingAlertUuid != null) 'blockingAlertUuid': blockingAlertUuid,
    };
  }
}

/// Modelo API para un elemento de `irregularities[]`.
///
/// Nota del feed real de Santiago de Chile: `detectionDateMillis` y `updateDateMillis`
/// vienen como `String` (`"1792088418248"`), por lo que usamos `_parseNullableInt`.
class WazeIrregularityApiModel {
  const WazeIrregularityApiModel({
    required this.id,
    required this.updateDateMillis,
    required this.jamLevel,
    required this.street,
    required this.city,
    required this.country,
    required this.speed,
    required this.regularSpeed,
    required this.delaySeconds,
    required this.length,
    required this.line,
  });

  final String id;
  final int? updateDateMillis;
  final int jamLevel;
  final String street;
  final String city;
  final String country;
  final double speed;
  final double regularSpeed;
  final int delaySeconds;
  final int length;
  final List<WazePointApiModel> line;

  factory WazeIrregularityApiModel.fromJson(Map<String, dynamic> json) {
    final rawLine = (json['line'] as List<dynamic>?) ?? const <dynamic>[];
    return WazeIrregularityApiModel(
      id: '${json['id'] ?? ''}',
      updateDateMillis: _parseNullableInt(
        json['updateDateMillis'] ?? json['detectionDateMillis'],
      ),
      jamLevel: _parseNullableInt(json['jamLevel']) ?? 3,
      street: (json['street'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      country: (json['country'] as String?) ?? '',
      speed: _parseNullableDouble(json['speed']) ?? 0.0,
      regularSpeed: _parseNullableDouble(json['regularSpeed']) ?? 0.0,
      delaySeconds: _parseNullableInt(json['delaySeconds']) ?? 0,
      length: _parseNullableInt(json['length']) ?? 0,
      line: rawLine
          .whereType<Map<String, dynamic>>()
          .where((p) => p['x'] != null && p['y'] != null)
          .map(WazePointApiModel.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (updateDateMillis != null) 'updateDateMillis': updateDateMillis,
      'jamLevel': jamLevel,
      'street': street,
      'city': city,
      'country': country,
      'speed': speed,
      'regularSpeed': regularSpeed,
      'delaySeconds': delaySeconds,
      'length': length,
      'line': line.map((p) => p.toJson()).toList(),
    };
  }
}
