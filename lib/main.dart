import 'package:flutter/material.dart';
import 'screens/dashboard_screen.dart';
import 'services/mapping_service.dart';
import 'services/native_bridge.dart';
import 'services/profile_service.dart';
import 'services/update_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final nativeBridge = NativeBridge();
  final profileService = ProfileService(nativeBridge);
  await profileService.load();
  final mappingService = MappingService(profileService);
  final updateService = UpdateService(nativeBridge);
  await updateService.loadCurrentVersion();

  runApp(
    TouchKeyApp(
      nativeBridge: nativeBridge,
      profileService: profileService,
      mappingService: mappingService,
      updateService: updateService,
    ),
  );
}

class TouchKeyApp extends StatelessWidget {
  final NativeBridge nativeBridge;
  final ProfileService profileService;
  final MappingService mappingService;
  final UpdateService? updateService;

  const TouchKeyApp({
    super.key,
    required this.nativeBridge,
    required this.profileService,
    required this.mappingService,
    this.updateService,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF00E5FF),
      brightness: Brightness.dark,
    ).copyWith(
      surface: const Color(0xFF0B0F17),
      primary: const Color(0xFF00E5FF),
      secondary: const Color(0xFF00E676),
    );

    return MaterialApp(
      title: 'TouchKey',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFF0B0F17),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0F1520),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: ListenableBuilder(
        listenable: profileService,
        builder: (context, _) => DashboardScreen(
          nativeBridge: nativeBridge,
          profileService: profileService,
          mappingService: mappingService,
          updateService: updateService,
        ),
      ),
    );
  }
}
