import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'config/theme.dart';
import 'screens/home_screen.dart';
import 'services/settings_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize settings service for user preferences
  await SettingsService().init();

  // Solid status bar, matching the bottom navigation bar
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: AppTheme.surface,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  ));
  
  runApp(const MindArtApp());
}

class MindArtApp extends StatelessWidget {
  const MindArtApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Load the current visual theme from settings
    final visualTheme = SettingsService().getTheme();
    
    return MaterialApp(
      title: 'MindArt',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.getThemeData(visualTheme),
      home: const HomeScreen(),
    );
  }
}
