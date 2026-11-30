import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../services/meditation_service.dart';
import '../models/visual_theme.dart';
import '../models/meditation.dart';
import '../widgets/meditation_card.dart';
import 'meditation_player_screen.dart';
import 'meditation_choice_screen.dart';
import 'gallery_screen.dart';
import 'settings_screen.dart';
import '../services/settings_service.dart';

/// Home screen showing list of available meditations
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final MeditationService _meditationService = MeditationService();
  final SettingsService _settingsService = SettingsService();
  int _selectedIndex = 0;
  late AppVisualTheme _visualTheme;

  @override
  void initState() {
    super.initState();
    _visualTheme = _settingsService.getTheme();
  }

  void _refreshTheme() {
    setState(() {
      _visualTheme = _settingsService.getTheme();
    });
  }

  @override
  Widget build(BuildContext context) {
    // If we're on settings screen, we should refresh the theme in case it was changed
    final isDark = _visualTheme == AppVisualTheme.blueNeon;
    
    return Scaffold(
      extendBodyBehindAppBar: true,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: AppTheme.getBackgroundGradient(_visualTheme),
          image: AppTheme.paperTexture,
        ),
        child: SafeArea(
          child: _buildBody(),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? AppTheme.primaryDark : AppTheme.getSurfaceColor(_visualTheme),
          boxShadow: [
            BoxShadow(
              color: isDark ? AppTheme.inkTextMuted : Colors.black12,
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: (index) {
            setState(() {
              _selectedIndex = index;
              // Always refresh theme when navigating
              _visualTheme = _settingsService.getTheme();
            });
          },
          backgroundColor: Colors.transparent,
          elevation: 0,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: isDark ? AppTheme.calmBlue : AppTheme.getPrimaryColor(_visualTheme),
          unselectedItemColor: isDark ? Colors.white54 : AppTheme.inkTextMuted,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.self_improvement),
              label: 'Meditate',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.folder_outlined),
              label: 'Saved sessions',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_selectedIndex) {
      case 0:
        return _buildMeditationList();
      case 1:
        return GalleryScreen(visualTheme: _visualTheme);
      case 2:
        return SettingsScreen(onThemeChanged: _refreshTheme);
      default:
        return _buildMeditationList();
    }
  }

  Widget _buildMeditationList() {
    final all = _meditationService.availableMeditations;
    MeditationInfo byTitle(String t) => all.firstWhere((m) => m.title == t);

    final tiles = <(String, IconData, VoidCallback)>[
      ('Relaxation', Icons.spa_outlined, () => _openChoice('Relaxation', Icons.spa_outlined, [
            (null, byTitle('Relaxation - Short')), // labelled "N minute session"
            (null, byTitle('Relaxation - Long')),
          ])),
      ('Body Scan', Icons.accessibility_new_outlined, () => _openChoice('Body Scan', Icons.accessibility_new_outlined, [
            ('Short session', byTitle('Body Scan - Short')),
            ('Long session', byTitle('Body Scan - Long')),
          ])),
      ('Transformation', Icons.change_circle_outlined,
          () => _startMeditation(byTitle('Transformation'))),
      ('Situational\nProcessing', Icons.psychology_outlined,
          () => _startMeditation(byTitle('Situational Processing'))),
    ];

    return LayoutBuilder(builder: (context, constraints) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        child: Column(
          children: [
            // logo and title
            Image.asset('assets/images/logo.png', height: 96),
            const SizedBox(height: 12),
            Text(
              'Mind Art',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.inkText,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Guided meditation with creative expression',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.inkTextSoft),
            ),
            const SizedBox(height: 32),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 1.0,
              children: [
                for (final (label, icon, onTap) in tiles)
                  _MeditationTile(label: label, icon: icon, onTap: onTap),
              ],
            ),
            const SizedBox(height: 36),
            Text(
              'Copyright © Dekyi-Lee Oldershaw 2026',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextMuted),
            ),
          ],
        ),
      );
    });
  }

  void _openChoice(String title, IconData icon, List<(String?, MeditationInfo)> options) {
    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => MeditationChoiceScreen(title: title, icon: icon, options: options),
        ))
        .then((_) => _refreshTheme());
  }

  void _startMeditation(MeditationInfo meditation) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => MeditationPlayerScreen(
          meditationInfo: meditation,
        ),
      ),
    ).then((_) => _refreshTheme()); // Refresh theme after coming back
  }
}


/// A calm, simple tile on the home screen: an icon and a name.
class _MeditationTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _MeditationTile({required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.inkText.withValues(alpha: 0.16)),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 44, color: AppTheme.inkText),
              const SizedBox(height: 14),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.inkText,
                      height: 1.2,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
