import 'package:latlong2/latlong.dart';

/// Regiones de servidores de teselas de Waze según el estándar de `waze-map`.
enum WazeTileRegion {
  /// Resto del Mundo (incluye Chile y toda Latinoamérica).
  row(
    id: 'row',
    label: 'Resto del Mundo (Chile / LatAm / Global)',
    urlTemplate: 'https://worldtiles{s}.waze.com/tiles/{z}/{x}/{y}.png',
  ),

  /// Norteamérica (EE. UU. y Canadá).
  us(
    id: 'us',
    label: 'Norteamérica (US / Canadá)',
    urlTemplate: 'https://livemap-tiles{s}.waze.com/tiles/{z}/{x}/{y}.png',
  ),

  /// Israel (cartografía local detallada).
  il(
    id: 'il',
    label: 'Israel (IL)',
    urlTemplate: 'https://il-livemap-tiles{s}.waze.com/tiles/{z}/{x}/{y}.png',
  );

  const WazeTileRegion({
    required this.id,
    required this.label,
    required this.urlTemplate,
  });

  final String id;
  final String label;
  final String urlTemplate;

  /// Subdominios balanceados para descarga paralela de teselas.
  static const List<String> subdomains = ['1', '2', '3', '4'];

  /// Zoom mínimo y máximo soportado por los servidores de Waze (`3` a `18`).
  static const double minZoom = 3.0;
  static const double maxZoom = 18.0;

  /// Detecta automáticamente el servidor de teselas óptimo según la ubicación.
  ///
  /// - Israel: latitud [29.4, 33.4], longitud [34.2, 35.9] -> `WazeTileRegion.il`
  /// - Norteamérica: latitud [14.5, 72.0], longitud [-170.0, -52.0] -> `WazeTileRegion.us`
  /// - Chile y resto del mundo -> `WazeTileRegion.row`
  static WazeTileRegion fromCoordinates(LatLng coords) {
    final lat = coords.latitude;
    final lng = coords.longitude;

    if (lat >= 29.4 && lat <= 33.4 && lng >= 34.2 && lng <= 35.9) {
      return WazeTileRegion.il;
    }
    if (lat >= 14.5 && lat <= 72.0 && lng >= -170.0 && lng <= -52.0) {
      return WazeTileRegion.us;
    }
    return WazeTileRegion.row;
  }
}
