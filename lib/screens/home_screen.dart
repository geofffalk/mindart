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
import 'about_screen.dart';
import '../services/settings_service.dart';

/// Home screen showing list of available meditations
class HomeScreen extends StatefulWidget {
  final int initialTab;
  const HomeScreen({super.key, this.initialTab = 0});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final MeditationService _meditationService = MeditationService();
  final SettingsService _settingsService = SettingsService();
  late int _selectedIndex = widget.initialTab;
  late AppVisualTheme _visualTheme;

  @override
  void initState() {
    super.initState();
    _visualTheme = _settingsService.getTheme();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // load the backgrounds for both orientations now, so turning the phone
    // shows the new one straight away
    for (final name in ['paper_texture', 'neon_backdrop']) {
      for (final suffix in ['', '_landscape']) {
        precacheImage(AssetImage('assets/images/$name$suffix.png'), context);
      }
    }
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
          image: AppTheme.paperTextureFor(context),
        ),
        child: SafeArea(
          child: _buildBody(),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppTheme.getSurfaceColor(_visualTheme),
          boxShadow: [
            BoxShadow(
              color: isDark ? AppTheme.inkTextMuted : Colors.black12,
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        // Own bar (not BottomNavigationBar) so a two-line label stays centred
        // and every icon stays on one line.
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, icon, label) in const [
                  (0, Icons.self_improvement, 'Meditate'),
                  (1, Icons.folder_outlined, 'Drawings'),
                  (2, Icons.info_outline, 'About'),
                  (3, Icons.settings_outlined, 'Settings'),
                ])
                  Expanded(
                    child: _NavItem(
                      icon: icon,
                      label: label,
                      selected: _selectedIndex == i,
                      selectedColor: isDark ? AppTheme.calmBlue : AppTheme.getPrimaryColor(_visualTheme),
                      color: isDark ? Colors.white.withValues(alpha: 0.78) : AppTheme.inkTextMuted,
                      onTap: () => setState(() {
                        _selectedIndex = i;
                        // Always refresh theme when navigating
                        _visualTheme = _settingsService.getTheme();
                      }),
                    ),
                  ),
              ],
            ),
          ),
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
        return const AboutScreen();
      case 3:
        return SettingsScreen(onThemeChanged: _refreshTheme);
      default:
        return _buildMeditationList();
    }
  }

  Widget _buildMeditationList() {
    final all = _meditationService.availableMeditations;
    MeditationInfo byTitle(String t) => all.firstWhere((m) => m.title == t);

    final tiles = <(String, IconData, VoidCallback)>[
      ('Body Scan', Icons.accessibility_new_outlined, () => _openChoice('Body Scan', Icons.accessibility_new_outlined, [
            ('Beginner', byTitle('Body Scan - Long')),
            ('Advanced', byTitle('Body Scan - Short')),
          ])),
      ('Transformation', Icons.change_circle_outlined,
          () => _startMeditation(byTitle('Transformation'))),
      ('Quick Scan', Icons.spa_outlined, () => _openChoice('Quick Scan', Icons.spa_outlined, [
            (null, byTitle('Relaxation - Short')), // labelled "N minute session"
            (null, byTitle('Relaxation - Long')),
          ])),
      ('Situational\nProcessing', Icons.psychology_outlined,
          () => _startMeditation(byTitle('Situational Processing'))),
    ];

    Widget tileGrid({double aspect = 1.0}) => GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 16,
          crossAxisSpacing: 16,
          childAspectRatio: aspect,
          children: [
            for (final (i, (label, icon, onTap)) in tiles.indexed)
              _MeditationTile(label: label, icon: icon, onTap: onTap, neonColour: _neonTile[i % 4]),
          ],
        );

    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth > constraints.maxHeight) {
        // landscape: title on the left, the four tiles on the right
        const pad = 20.0, gap = 16.0;
        final gridW = constraints.maxWidth * 0.58 - pad;
        final gridH = constraints.maxHeight - 2 * pad;
        final tileW = (gridW - gap) / 2, tileH = (gridH - gap) / 2;
        return Padding(
          padding: const EdgeInsets.all(pad),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset('assets/images/logo.png', height: 72),
                      const SizedBox(height: 10),
                      Text(
                        'Mind Art',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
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
                      const SizedBox(height: 18),
                      Text(
                        'Copyright © Dekyi-Lee Oldershaw 2026',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextMuted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: pad),
              SizedBox(
                width: gridW,
                child: Center(
                  child: tileGrid(aspect: (tileW / tileH).clamp(0.8, 2.6)),
                ),
              ),
            ],
          ),
        );
      }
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
            tileGrid(),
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

  static const _neonTile = [
    Color(0xFF5CE8F7), // cyan
    Color(0xFFFF4FD8), // magenta
    Color(0xFF9D7BFF), // violet
    Color(0xFF7CFFB2), // mint
  ];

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
  final Color neonColour;
  const _MeditationTile(
      {required this.label, required this.icon, required this.onTap, required this.neonColour});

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
            border: AppTheme.isNeon
                ? Border.all(color: neonColour.withValues(alpha: 0.75), width: 1.5)
                : Border.all(color: AppTheme.inkText.withValues(alpha: 0.16)),
            boxShadow: AppTheme.isNeon
                ? [BoxShadow(color: neonColour.withValues(alpha: 0.35), blurRadius: 18, spreadRadius: 1)]
                : null,
          ),
          padding: const EdgeInsets.all(16),
          // shrinks to fit shorter tiles (landscape)
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 44, color: AppTheme.isNeon ? neonColour : AppTheme.inkText),
              const SizedBox(height: 14),
              // whole words only: shrink to fit rather than wrap mid-word
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  softWrap: false,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.inkText,
                        height: 1.2,
                      ),
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}


/// One tab of the bottom bar: icon with a centred label (up to two lines).
class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final Color color;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = selected ? selectedColor : color;
    return Semantics(
      button: true,
      selected: selected,
      label: label.replaceAll('\n', ' '),
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 40,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: c, size: 26),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  color: c,
                  fontSize: 12.5,
                  height: 1.15,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
