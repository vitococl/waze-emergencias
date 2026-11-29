import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../domain/models/waze_event.dart';
import '../../../core/waze_map_styles.dart';

/// Panel desplegable inferior (`ModalBottomSheet`) que muestra el detalle completo
/// de un accidente o incidente de Waze al tocar su marcador en el mapa, y ofrece
/// navegación directa hacia el lugar mediante Waze.
class IncidentDetailSheet extends StatelessWidget {
  const IncidentDetailSheet({
    super.key,
    required this.event,
    required this.distanceMeters,
    required this.onNavigateWithWaze,
    required this.onCenterOnMap,
  });

  final WazeEvent event;
  final double? distanceMeters;
  final Future<void> Function(LatLng destination) onNavigateWithWaze;
  final VoidCallback onCenterOnMap;

  @override
  Widget build(BuildContext context) {
    final Color primaryColor = WazeMapStyles.colorForEvent(event);
    final LatLng? coords = event.location;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Barra superior de arrastre del BottomSheet
            Center(
              child: Container(
                width: 42,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),

            // Encabezado: Icono, Etiqueta de Gravedad y Antigüedad
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: primaryColor.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    event.type.emoji,
                    style: const TextStyle(fontSize: 26),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: primaryColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _badgeLabel(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          if (event.reportByMunicipalityUser)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.blue.shade200),
                              ),
                              child: Text(
                                'REPORTE OFICIAL / PARTNER',
                                style: TextStyle(
                                  color: Colors.blue.shade900,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        event.street.isNotEmpty
                            ? event.street
                            : 'Ubicación sin nombre de vía',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              height: 1.2,
                            ),
                      ),
                      if (event.city.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${event.city}${event.country.isNotEmpty ? ' (${event.country == "CI" || event.country == "CL" ? "Chile" : event.country})' : ''}',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Colors.grey.shade700,
                                    fontWeight: FontWeight.w500,
                                  ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Centrar en el mapa',
                  onPressed: onCenterOnMap,
                  icon: const Icon(Icons.center_focus_strong),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Descripción del incidente (si existe)
            if (event.reportDescription.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.notes_rounded,
                      size: 18,
                      color: Colors.grey.shade800,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        event.reportDescription,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Tarjetas de métricas operativas (Tiempo, Distancia, Confiabilidad, Confianza)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _MetricChip(
                  icon: Icons.access_time_filled,
                  label: 'Reportado',
                  value: _formatElapsedTime(event.reportedAt),
                  color: Colors.blueGrey.shade700,
                ),
                if (distanceMeters != null)
                  _MetricChip(
                    icon: Icons.near_me,
                    label: 'Distancia unidad',
                    value: _formatDistance(distanceMeters!),
                    color: Colors.indigo.shade700,
                  ),
                _MetricChip(
                  icon: Icons.verified_user,
                  label: 'Confiabilidad',
                  value: '${event.reliability}/10',
                  color: event.reliability >= 6
                      ? Colors.green.shade700
                      : Colors.orange.shade800,
                ),
                _MetricChip(
                  icon: Icons.thumb_up_alt_rounded,
                  label: 'Confianza / Apoyos',
                  value: '${event.confidence}/10 (${event.thumbsUp} 👍)',
                  color: Colors.teal.shade700,
                ),
                if (event.lengthMeters > 0)
                  _MetricChip(
                    icon: Icons.straighten,
                    label: 'Longitud afectada',
                    value: '${event.lengthMeters} m',
                    color: Colors.deepPurple.shade700,
                  ),
                if (event.delaySeconds > 0)
                  _MetricChip(
                    icon: Icons.timer_outlined,
                    label: 'Demora estimada',
                    value: '+${(event.delaySeconds / 60).ceil()} min',
                    color: Colors.red.shade700,
                  ),
              ],
            ),

            const SizedBox(height: 14),

            // Coordenadas exactas
            if (coords != null)
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Coordenadas: ${coords.latitude.toStringAsFixed(5)}, ${coords.longitude.toStringAsFixed(5)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),

            const SizedBox(height: 18),

            // Botón principal de acción: Llamar a Waze para ir al lugar
            if (coords != null)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0099FF), // Azul Waze
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => onNavigateWithWaze(coords),
                  icon: const Icon(Icons.navigation_rounded, size: 22),
                  label: const Text(
                    'Ir al incidente con Waze',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _badgeLabel() {
    if (event.type == WazeEventType.accident) {
      if (event.rawSubtype == 'ACCIDENT_MAJOR') return 'ACCIDENTE GRAVE';
      if (event.rawSubtype == 'ACCIDENT_MINOR') return 'ACCIDENTE LEVE';
      return 'ACCIDENTE REPORTADO';
    }
    if (event.prettySubtype.isNotEmpty) {
      return event.prettySubtype.toUpperCase();
    }
    return event.type.label.toUpperCase();
  }

  String _formatElapsedTime(DateTime? reportedAt) {
    if (reportedAt == null) return 'Reciente';
    final Duration diff = DateTime.now().difference(reportedAt);
    final String hhmm =
        '${reportedAt.hour.toString().padLeft(2, '0')}:${reportedAt.minute.toString().padLeft(2, '0')}';
    if (diff.inMinutes < 1) return 'Hace instantes ($hhmm)';
    if (diff.inMinutes < 60) return 'Hace ${diff.inMinutes} min ($hhmm)';
    final int hours = diff.inHours;
    final int mins = diff.inMinutes % 60;
    return 'Hace ${hours}h ${mins}m ($hhmm)';
  }

  String _formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
