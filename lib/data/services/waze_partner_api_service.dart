import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/waze_feed_api_model.dart';

/// Servicio sin estado para consultar el feed JSON de Waze Partner Hub.
///
/// Cumple con el contrato de `waze-partner-api`:
/// - Timeout estricto de 10 segundos.
/// - Decodificación explícita UTF-8 (`utf8.decode(response.bodyBytes)`).
/// - Parseo en un Isolate secundario mediante `compute()`.
class WazePartnerApiService {
  WazePartnerApiService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  /// Timeout máximo de 10 segundos según contrato de Waze Partner API.
  static const Duration requestTimeout = Duration(seconds: 10);

  /// Obtiene y parsea el feed desde [feedUrl].
  Future<WazeFeedApiModel> fetchFeed({
    required String feedUrl,
    LatLng referenceLocation = const LatLng(-33.4489, -70.6693),
  }) async {
    final trimmedUrl = feedUrl.trim();
    if (trimmedUrl.isEmpty) {
      throw const FormatException(
        'No se ha configurado la URL del feed. Ingrésala en Configuración.',
      );
    }

    final Uri uri = Uri.parse(trimmedUrl);
    final http.Response response = await _httpClient
        .get(
          uri,
          headers: const {
            HttpHeaders.acceptHeader: 'application/json',
          },
        )
        .timeout(requestTimeout);

    if (response.statusCode == 200) {
      // Decodificar explícitamente en UTF-8 para preservar tildes y caracteres internacionales
      final String utf8Body = utf8.decode(response.bodyBytes);
      return compute(parseWazeFeedResponse, utf8Body);
    } else if (response.statusCode == 403) {
      throw const HttpException(
        '403 Forbidden: El UUID del feed no corresponde al entorno o Partner ID.',
      );
    } else if (response.statusCode == 404) {
      throw const HttpException(
        '404 Not Found: Verifica la URL del feed en Waze Partner Hub.',
      );
    } else {
      throw HttpException(
        'Error HTTP ${response.statusCode} al consultar el feed de Waze.',
      );
    }
  }
}
