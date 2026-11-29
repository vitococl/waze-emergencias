import 'package:flutter/material.dart';

import 'data/repositories/waze_feed_repository.dart';
import 'data/services/location_service.dart';
import 'data/services/waze_partner_api_service.dart';
import 'ui/features/emergency_map/view_models/emergency_map_view_model.dart';
import 'ui/features/emergency_map/views/emergency_map_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final apiService = WazePartnerApiService();
  final feedRepository = WazeFeedRepository(apiService: apiService);
  final locationService = LocationService();
  final viewModel = EmergencyMapViewModel(
    feedRepository: feedRepository,
    locationService: locationService,
  );

  runApp(WazeEmergencyApp(viewModel: viewModel));
}

/// Aplicación principal de respuesta a emergencias integrada con Waze Partner Hub.
class WazeEmergencyApp extends StatelessWidget {
  const WazeEmergencyApp({
    super.key,
    required this.viewModel,
  });

  final EmergencyMapViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Waze Emergencias',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0099FF),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: EmergencyMapScreen(viewModel: viewModel),
    );
  }
}
