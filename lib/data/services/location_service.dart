import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Resultado de la consulta de ubicación del dispositivo.
class DeviceLocationResult {
  const DeviceLocationResult({
    required this.coordinates,
    required this.isRealGps,
    this.heading,
    this.statusMessage,
  });

  final LatLng coordinates;
  final bool isRealGps;
  final double? heading;
  final String? statusMessage;
}

/// Servicio encargado de obtener y escuchar la ubicación GPS del dispositivo.
///
/// Ubicación de respaldo inicial: Santiago de Chile (`-33.4489, -70.6693`).
class LocationService {
  /// Coordenadas por defecto en Chile (Plaza Baquedano / Centro de Santiago).
  static const LatLng defaultChileCenter = LatLng(-33.4489, -70.6693);

  /// Obtiene la ubicación actual del dispositivo o retorna la ubicación por defecto en Chile
  /// si el GPS está desactivado o el permiso fue denegado.
  Future<DeviceLocationResult> getCurrentLocation() async {
    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const DeviceLocationResult(
          coordinates: defaultChileCenter,
          isRealGps: false,
          statusMessage:
              'GPS desactivado. Usando ubicación base en Santiago, Chile.',
        );
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return const DeviceLocationResult(
            coordinates: defaultChileCenter,
            isRealGps: false,
            statusMessage:
                'Permiso de ubicación denegado. Mostrando Santiago, Chile.',
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return const DeviceLocationResult(
          coordinates: defaultChileCenter,
          isRealGps: false,
          statusMessage:
              'Permiso de ubicación bloqueado permanentemente. Mostrando Santiago, Chile.',
        );
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );

      return DeviceLocationResult(
        coordinates: LatLng(position.latitude, position.longitude),
        isRealGps: true,
        heading: position.heading,
      );
    } catch (_) {
      return const DeviceLocationResult(
        coordinates: defaultChileCenter,
        isRealGps: false,
        statusMessage:
            'No se pudo obtener señal GPS. Usando ubicación base en Chile.',
      );
    }
  }

  /// Flujo continuo de ubicación para actualizar el pin de la unidad de emergencia.
  Stream<DeviceLocationResult> watchLocation() {
    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 15, // Actualizar cada 15 metros de desplazamiento
    );

    return Geolocator.getPositionStream(locationSettings: locationSettings).map(
      (position) => DeviceLocationResult(
        coordinates: LatLng(position.latitude, position.longitude),
        isRealGps: true,
        heading: position.heading,
      ),
    );
  }
}
