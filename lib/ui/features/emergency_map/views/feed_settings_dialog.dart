import 'package:flutter/material.dart';

import '../../../../domain/models/waze_tile_region.dart';

/// Diálogo de configuración para la URL del feed de Waze Partner Hub,
/// umbral de confiabilidad (`reliability`), intervalo de refresco (mín. 2 min)
/// y servidor regional de teselas.
class FeedSettingsDialog extends StatefulWidget {
  const FeedSettingsDialog({
    super.key,
    required this.currentFeedUrl,
    required this.currentMinReliability,
    required this.currentRefreshIntervalMinutes,
    required this.currentRegionOverride,
    required this.detectedRegion,
    required this.appVersion,
    required this.appBuildNumber,
    required this.onSave,
    required this.onRequestCloseApp,
  });

  final String currentFeedUrl;
  final int currentMinReliability;
  final int currentRefreshIntervalMinutes;
  final WazeTileRegion? currentRegionOverride;
  final WazeTileRegion detectedRegion;
  final String appVersion;
  final String appBuildNumber;
  final Future<void> Function({
    required String feedUrl,
    required int minReliability,
    required int refreshIntervalMinutes,
    required WazeTileRegion? regionOverride,
  }) onSave;
  final VoidCallback onRequestCloseApp;

  @override
  State<FeedSettingsDialog> createState() => _FeedSettingsDialogState();
}

class _FeedSettingsDialogState extends State<FeedSettingsDialog> {
  late final TextEditingController _urlController;
  late int _minReliability;
  late int _refreshIntervalMinutes;
  WazeTileRegion? _regionOverride;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.currentFeedUrl);
    _minReliability = widget.currentMinReliability;
    _refreshIntervalMinutes = widget.currentRefreshIntervalMinutes.clamp(2, 30);
    _regionOverride = widget.currentRegionOverride;
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.settings_input_antenna, color: Color(0xFF0099FF)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Configuración Waze Partner Hub',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'URL del Feed (JSON format=1)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _urlController,
              maxLines: 3,
              minLines: 2,
              decoration: InputDecoration(
                hintText:
                    'https://www.waze.com/row-partnerhub-api/partners/.../waze-feeds/...?format=1',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding: const EdgeInsets.all(12),
                suffixIcon: IconButton(
                  tooltip: 'Limpiar URL',
                  icon: const Icon(Icons.clear),
                  onPressed: () => _urlController.clear(),
                ),
              ),
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
            const Divider(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Refresco automático del feed:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                Text(
                  'Cada $_refreshIntervalMinutes min',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0099FF),
                  ),
                ),
              ],
            ),
            Slider(
              value: _refreshIntervalMinutes.toDouble(),
              min: 2,
              max: 30,
              divisions: 28,
              label: '$_refreshIntervalMinutes min',
              onChanged: (val) {
                setState(() {
                  _refreshIntervalMinutes = val.round().clamp(2, 30);
                });
              },
            ),
            const Text(
              'Mínimo 2 minutos para cumplir las políticas del Partner Hub de Waze.',
              style: TextStyle(fontSize: 11, color: Colors.black54),
            ),
            const Divider(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Confiabilidad mínima (Reliability):',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                Text(
                  '$_minReliability / 10',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0099FF),
                  ),
                ),
              ],
            ),
            Slider(
              value: _minReliability.toDouble(),
              min: 0,
              max: 10,
              divisions: 10,
              label: '$_minReliability',
              onChanged: (val) {
                setState(() {
                  _minReliability = val.round();
                });
              },
            ),
            Text(
              _minReliability >= 6
                  ? 'Recomendado por Waze (>= 6): filtra reportes no verificados.'
                  : 'Mostrando todos los reportes (incluyendo confiabilidad baja).',
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
            const Divider(height: 28),
            const Text(
              'Servidor de Teselas del Mapa Waze',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<WazeTileRegion?>(
              initialValue: _regionOverride,
              isExpanded: true,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: [
                DropdownMenuItem<WazeTileRegion?>(
                  value: null,
                  child: Text(
                    'Automático por GPS (${widget.detectedRegion.id.toUpperCase()})',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                for (final region in WazeTileRegion.values)
                  DropdownMenuItem<WazeTileRegion?>(
                    value: region,
                    child: Text(
                      region.label,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
              onChanged: (value) {
                setState(() {
                  _regionOverride = value;
                });
              },
            ),
            const Divider(height: 28),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFB71C1C),
                  side: const BorderSide(color: Color(0xFFB71C1C)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _isSaving
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        widget.onRequestCloseApp();
                      },
                icon: const Icon(Icons.power_settings_new_rounded, size: 18),
                label: const Text(
                  'Cerrar aplicación',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.emergency_share_rounded,
                      color: Colors.white,
                      size: 16,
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
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        Text(
                          'Versión ${widget.appVersion} • Build ${widget.appBuildNumber}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black54,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _isSaving
              ? null
              : () async {
                  setState(() => _isSaving = true);
                  await widget.onSave(
                    feedUrl: _urlController.text,
                    minReliability: _minReliability,
                    refreshIntervalMinutes: _refreshIntervalMinutes,
                    regionOverride: _regionOverride,
                  );
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.save_rounded, size: 18),
          label: const Text('Guardar y Actualizar'),
        ),
      ],
    );
  }
}
