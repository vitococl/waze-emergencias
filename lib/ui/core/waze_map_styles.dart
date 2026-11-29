import 'package:flutter/material.dart';
import '../../domain/models/waze_event.dart';

/// Estilos visuales oficiales de Waze definidos en la habilidad `waze-map`.
class WazeMapStyles {
  const WazeMapStyles._();

  /// Color de polilínea según `jamLevel` (0 a 5) de acuerdo con `waze-map`:
  /// - 0: Free flow (`#4CAF50`)
  /// - 1: Light traffic (`#8BC34A`)
  /// - 2: Moderate traffic (`#FF9800`)
  /// - 3: Heavy traffic (`#F44336`)
  /// - 4: Standstill (`#B71C1C`)
  /// - 5: Blocked / closed (`#4A148C`)
  static Color colorForJamLevel(int level) {
    return switch (level) {
      0 => const Color(0xFF4CAF50).withValues(alpha: 0.65),
      1 => const Color(0xFF8BC34A).withValues(alpha: 0.90),
      2 => const Color(0xFFFF9800).withValues(alpha: 0.90),
      3 => const Color(0xFFF44336).withValues(alpha: 0.90),
      4 => const Color(0xFFB71C1C).withValues(alpha: 0.90),
      5 => const Color(0xFF4A148C).withValues(alpha: 0.90),
      _ => const Color(0xFFF44336).withValues(alpha: 0.90),
    };
  }

  /// Grosor de línea en píxeles según `jamLevel`.
  static double strokeWidthForJamLevel(int level) {
    return switch (level) {
      0 => 3.5,
      1 || 2 => 5.0,
      _ => 6.0,
    };
  }

  /// Color principal para marcadores y etiquetas de cada evento.
  static Color colorForEvent(WazeEvent event) {
    if (event.type == WazeEventType.accident) {
      return event.isMajorAccident
          ? const Color(0xFFD32F2F) // Rojo crítico para ACCIDENT_MAJOR
          : const Color(0xFFF57C00); // Naranja intenso para ACCIDENT_MINOR
    }
    return switch (event.type) {
      WazeEventType.roadClosure => const Color(0xFF4A148C),
      WazeEventType.hazard => const Color(0xFFE65100),
      WazeEventType.trafficJam => colorForJamLevel(event.level),
      WazeEventType.irregularity => const Color(0xFFC62828),
      WazeEventType.police => const Color(0xFF1565C0),
      WazeEventType.accident => const Color(0xFFD32F2F),
    };
  }

  /// Ícono vectorial representativo para acompañar el marcador o panel.
  static IconData iconForEvent(WazeEvent event) {
    return switch (event.type) {
      WazeEventType.accident =>
        event.isMajorAccident ? Icons.car_crash : Icons.minor_crash,
      WazeEventType.roadClosure => Icons.block,
      WazeEventType.hazard => Icons.warning_amber_rounded,
      WazeEventType.trafficJam => Icons.traffic,
      WazeEventType.irregularity => Icons.trending_up,
      WazeEventType.police => Icons.local_police,
    };
  }
}
