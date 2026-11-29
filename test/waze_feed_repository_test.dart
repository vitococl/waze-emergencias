import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:waze_emergency_response/data/models/waze_feed_api_model.dart';
import 'package:waze_emergency_response/data/repositories/waze_feed_repository.dart';
import 'package:waze_emergency_response/data/services/location_service.dart';
import 'package:waze_emergency_response/data/services/waze_partner_api_service.dart';
import 'package:waze_emergency_response/domain/models/waze_event.dart';
import 'package:waze_emergency_response/domain/models/waze_tile_region.dart';
import 'package:waze_emergency_response/ui/features/emergency_map/view_models/emergency_map_view_model.dart';

void main() {
  group('WazeTileRegion.fromCoordinates', () {
    test('selecciona servidor ROW (worldtiles) para Chile', () {
      const santiago = LatLng(-33.4489, -70.6693);
      expect(WazeTileRegion.fromCoordinates(santiago), WazeTileRegion.row);
    });

    test('selecciona servidor IL (il-livemap-tiles) para Tel Aviv', () {
      const telAviv = LatLng(32.0853, 34.7818);
      expect(WazeTileRegion.fromCoordinates(telAviv), WazeTileRegion.il);
    });

    test('selecciona servidor US (livemap-tiles) para Norteamérica', () {
      const newYork = LatLng(40.7128, -74.0060);
      expect(WazeTileRegion.fromCoordinates(newYork), WazeTileRegion.us);
    });
  });

  group('WazeFeedApiModel & WazeFeedRepository Normalization', () {
    test('convierte x/y de Waze en LatLng(y, x) y fusiona cierres con jams', () {
      const rawJson = '''
      {
        "startTimeMillis": 1791446394233,
        "endTimeMillis": 1791449994233,
        "alerts": [
          {
            "uuid": "acc-1",
            "type": "ACCIDENT",
            "subtype": "ACCIDENT_MAJOR",
            "pubMillis": 1791448014000,
            "location": {"x": -70.6506, "y": -33.4372},
            "street": "Alameda",
            "city": "Santiago",
            "country": "CL",
            "reliability": 9,
            "confidence": 8,
            "reportRating": 5,
            "nThumbsUp": 12,
            "reportDescription": "Colisión múltiple",
            "reportByMunicipalityUser": "false"
          },
          {
            "uuid": "close-1",
            "type": "ROAD_CLOSED",
            "subtype": "ROAD_CLOSED_HAZARD",
            "pubMillis": 1791448000000,
            "location": {"x": -70.6600, "y": -33.4400},
            "street": "Av. Santa Rosa",
            "city": "Santiago",
            "country": "CL",
            "reliability": 10
          }
        ],
        "jams": [
          {
            "uuid": 1167570011,
            "pubMillis": 1791448300000,
            "level": 5,
            "speedKMH": 0.0,
            "length": 410,
            "delay": -1,
            "street": "Av. Santa Rosa",
            "city": "Santiago",
            "country": "CL",
            "blockingAlertUuid": "close-1",
            "line": [
              {"x": -70.6600, "y": -33.4400},
              {"x": -70.6605, "y": -33.4450}
            ]
          }
        ]
      }
      ''';

      final apiModel = parseWazeFeedResponse(rawJson);
      final repository = WazeFeedRepository(
        apiService: WazePartnerApiService(),
      );
      final snapshot = repository.normalizeApiFeed(apiModel);

      // El jam bloqueado se fusiona con `close-1`, por lo que hay 2 eventos en total
      expect(snapshot.events.length, 2);
      expect(snapshot.countsByType[WazeEventType.accident], 1);
      expect(snapshot.countsByType[WazeEventType.roadClosure], 1);

      final accident = snapshot.events.firstWhere(
        (e) => e.type == WazeEventType.accident,
      );
      expect(accident.isMajorAccident, isTrue);
      expect(accident.location?.latitude, closeTo(-33.4372, 0.0001));
      expect(accident.location?.longitude, closeTo(-70.6506, 0.0001));

      final closure = snapshot.events.firstWhere(
        (e) => e.type == WazeEventType.roadClosure,
      );
      expect(closure.coordinates.length, 2);
      expect(closure.lengthMeters, 410);
    });

    test('procesa correctamente el feed real de Santiago de Chile (CI, irregularities con timestamps String y subtipo vacío)', () {
      const santiagoLiveSampleJson = '''
      {
        "startTimeMillis": 1792089262271,
        "endTimeMillis": 1792089322271,
        "alerts": [
          {
            "country": "CI",
            "city": "Santiago",
            "reportRating": 2,
            "reportByMunicipalityUser": "false",
            "confidence": 0,
            "reliability": 6,
            "type": "ACCIDENT",
            "uuid": "542f72f8-8fd6-4083-a0eb-f644d10f1bf0",
            "magvar": 329,
            "subtype": "",
            "street": "Vía Local",
            "location": {
              "x": -70.659472,
              "y": -33.462871
            },
            "pubMillis": 1792087429000
          }
        ],
        "irregularities": [
          {
            "country": "CI",
            "nThumbsUp": 0,
            "city": "Las Condes",
            "line": [
              {"x": -70.578246, "y": -33.410688},
              {"x": -70.568773, "y": -33.408374}
            ],
            "causeType": "ACCIDENT",
            "causeAlert": {
              "country": "CI",
              "nThumbsUp": 0,
              "city": "Las Condes",
              "reportRating": 5,
              "confidence": 0,
              "reliability": 5,
              "type": "ACCIDENT",
              "uuid": "8fa2136f-a1f1-4605-8306-b664db41eb53",
              "speed": 0,
              "reportMood": 30,
              "magvar": 54,
              "subtype": "ACCIDENT_MAJOR",
              "street": "Av. Apoquindo",
              "id": "alerts-8fa2136f-a1f1-4605-8306-b664db41eb53",
              "location": {
                "x": -70.569103,
                "y": -33.408469
              },
              "pubMillis": 1792087101912
            },
            "updateDateMillis": "1792089242077",
            "type": "Small",
            "id": 144157305,
            "detectionDateMillis": "1792088418248",
            "speed": 6.46,
            "regularSpeed": 20.89,
            "delaySeconds": 456,
            "length": 1029,
            "jamLevel": 4,
            "street": "Av. Apoquindo",
            "severity": 5
          }
        ],
        "jams": []
      }
      ''';

      final apiModel = parseWazeFeedResponse(santiagoLiveSampleJson);
      final repository = WazeFeedRepository(
        apiService: WazePartnerApiService(),
      );

      final snapshot = repository.normalizeApiFeed(apiModel);
      expect(snapshot.events.length, 2);

      final accident = snapshot.events.firstWhere(
        (e) => e.type == WazeEventType.accident,
      );
      expect(accident.country, 'CI');
      expect(accident.rawSubtype, '');
      expect(accident.isMajorAccident, isFalse);
      expect(accident.location?.latitude, closeTo(-33.462871, 0.00001));
      expect(accident.location?.longitude, closeTo(-70.659472, 0.00001));

      final irregularity = snapshot.events.firstWhere(
        (e) => e.type == WazeEventType.irregularity,
      );
      expect(irregularity.id, 'irr_144157305');
      expect(irregularity.uuid, '144157305');
      expect(irregularity.reportedAtMillis, 1792089242077);
      expect(irregularity.coordinates.length, 2);
    });
  });

  group('EmergencyMapViewModel autocierre en segundo plano', () {
    test(
      'cierra la aplicación al 3.er intento de refresco fuera de primer plano y reinicia contador al volver',
      () async {
        int closeCount = 0;
        final vm = EmergencyMapViewModel(
          feedRepository: WazeFeedRepository(
            apiService: WazePartnerApiService(),
          ),
          locationService: LocationService(),
          onCloseAppOverride: () async {
            closeCount++;
          },
        );

        // Pasar a segundo plano
        vm.handleAppLifecycleState(AppLifecycleState.paused);
        expect(vm.isInForeground, isFalse);

        // Intento 1 y 2 en segundo plano: aún no debe cerrarse
        await vm.onPollingTick();
        expect(vm.backgroundFeedAttempts, 1);
        expect(closeCount, 0);

        await vm.onPollingTick();
        expect(vm.backgroundFeedAttempts, 2);
        expect(closeCount, 0);

        // Si vuelve a primer plano antes del 3.er intento, reinicia el contador
        vm.handleAppLifecycleState(AppLifecycleState.resumed);
        expect(vm.isInForeground, isTrue);
        expect(vm.backgroundFeedAttempts, 0);

        // Pasa nuevamente a segundo plano y alcanza 3 intentos consecutivos
        vm.handleAppLifecycleState(AppLifecycleState.paused);
        await vm.onPollingTick(); // 1
        await vm.onPollingTick(); // 2
        expect(closeCount, 0);

        await vm.onPollingTick(); // 3 -> Cierre automático
        expect(vm.backgroundFeedAttempts, 3);
        expect(closeCount, 1);

        vm.dispose();
      },
    );
  });
}
