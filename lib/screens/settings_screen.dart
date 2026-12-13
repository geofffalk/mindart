import '../config/flavor.dart';
import 'package:flutter/material.dart';
import '../models/drawing_level.dart';
import '../config/theme.dart';
import '../services/settings_service.dart';
import '../services/ai_enhance_service.dart';
import '../models/visual_theme.dart';
import '../main.dart' show applyStyle, markStyleChanged;

/// Screen for managing user preferences and app settings
class SettingsScreen extends StatefulWidget {
  final VoidCallback? onThemeChanged;
  
  const SettingsScreen({
    super.key,
    this.onThemeChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settingsService = SettingsService();
  late String _selectedGender;
  late AppVisualTheme _selectedTheme;
  late DrawingLevel _drawingLevel;

  @override
  void initState() {
    super.initState();
    _selectedGender = _settingsService.getGender();
    _selectedTheme = _settingsService.getTheme();
    _drawingLevel = _settingsService.getDrawingLevel();
    _aiConsent = _settingsService.getAiConsent();
    _loadAiCredits();
  }

  bool _aiConsent = false;
  int? _aiCredits;

  /// Asks the server only once the person has agreed to use AI enhance.
  Future<void> _loadAiCredits() async {
    final ai = AiEnhanceService.instance;
    if (ai == null || !_aiConsent) return;
    try {
      final c = await ai.credits();
      if (mounted) setState(() => _aiCredits = c);
    } catch (_) {
      // offline: shown as a dash
    }
  }

  void _onGenderChanged(String? value) {
    if (value != null) {
      setState(() {
        _selectedGender = value;
      });
      _settingsService.setGender(value);
    }
  }

  void _onStyleChanged(AppVisualTheme? value) {
    if (value == null || value == _selectedTheme) return;
    _settingsService.setTheme(value);
    markStyleChanged();
    applyStyle(value); // restyles the whole app
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppTheme.getBackgroundGradient(_selectedTheme),
        image: AppTheme.paperTextureFor(context),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          // comfortable line length when the screen is wide (landscape)
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Settings',
                      style: Theme.of(context).textTheme.displayMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.inkText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Personalize your meditation experience',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white60 : AppTheme.inkTextSoft,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Settings Section - Bio-Information
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Text(
                  'Biological Form',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppTheme.getPrimaryColor(_selectedTheme),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              // Gender Selection Container
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white.withValues(alpha: 0.05) : AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white12 : Colors.black12),
                ),
                child: Material(
                  // ripples show on the card (a Material above its colour)
                  type: MaterialType.transparency,
                  child: Column(
                  children: [
                    RadioListTile<String>(
                      title: Text('Woman', style: TextStyle(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.inkText)),
                      subtitle: Text('Use feminine body visualizations', style: TextStyle(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white54 : AppTheme.inkTextSoft, fontSize: 12)),
                      value: 'woman',
                      groupValue: _selectedGender,
                      onChanged: _onGenderChanged,
                      activeColor: AppTheme.getPrimaryColor(_selectedTheme),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    Divider(height: 1, color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white12 : Colors.black12),
                    RadioListTile<String>(
                      title: Text('Man', style: TextStyle(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.inkText)),
                      subtitle: Text('Use masculine body visualizations', style: TextStyle(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white54 : AppTheme.inkTextSoft, fontSize: 12)),
                      value: 'man',
                      groupValue: _selectedGender,
                      onChanged: _onGenderChanged,
                      activeColor: AppTheme.getPrimaryColor(_selectedTheme),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ],
                ),
                ),
              ),

              const SizedBox(height: 20),

              // Appearance
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Text(
                  'Appearance',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppTheme.getPrimaryColor(_selectedTheme),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white.withValues(alpha: 0.05) : AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white12 : Colors.black12),
                ),
                child: Material(
                  // ripples show on the card (a Material above its colour)
                  type: MaterialType.transparency,
                  child: Column(
                  children: [
                    for (final (theme, blurb) in const [
                      (AppVisualTheme.pencil, 'Ink on warm handmade paper'),
                      (AppVisualTheme.blueNeon, 'Dark and electric, with glowing lines'),
                    ]) ...[
                      RadioListTile<AppVisualTheme>(
                        title: Text(theme.displayName, style: TextStyle(color: AppTheme.inkText)),
                        subtitle: Text(blurb, style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                        value: theme,
                        groupValue: _selectedTheme,
                        onChanged: _onStyleChanged,
                        activeColor: AppTheme.getPrimaryColor(_selectedTheme),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      if (theme == AppVisualTheme.pencil)
                        Divider(height: 1, color: AppTheme.divider),
                    ],
                  ],
                ),
                ),
              ),

              const SizedBox(height: 20),

              // Drawing tools: Basic, Standard, Advanced
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Text(
                  'Drawing tools',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppTheme.getPrimaryColor(_selectedTheme),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white.withValues(alpha: 0.05) : AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white12 : Colors.black12),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [
                      for (final level in DrawingLevel.values) ...[
                        RadioListTile<DrawingLevel>(
                          title: Text(level.displayName,
                              style: TextStyle(
                                  color: level.available ? AppTheme.inkText : AppTheme.inkTextMuted)),
                          subtitle: Text(level.blurb, style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                          value: level,
                          groupValue: _drawingLevel,
                          onChanged: level.available
                              ? (v) {
                                  if (v == null) return;
                                  setState(() => _drawingLevel = v);
                                  _settingsService.setDrawingLevel(v);
                                }
                              : null,
                          activeColor: AppTheme.getPrimaryColor(_selectedTheme),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        if (level != DrawingLevel.values.last) Divider(height: 1, color: AppTheme.divider),
                      ],
                    ],
                  ),
                ),
              ),

              // AI enhance: credits, and whether drawings may be sent
              if (AiEnhanceService.instance != null) ...[
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  child: Text(
                    'AI enhance',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppTheme.getPrimaryColor(_selectedTheme),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white.withValues(alpha: 0.05) : AppTheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white12 : Colors.black12),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(Icons.auto_awesome_outlined, color: AppTheme.primary),
                          title: Text('Credits', style: TextStyle(color: AppTheme.inkText)),
                          subtitle: Text('Each image made uses one', style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                          trailing: Text(_aiCredits == null ? '–' : '$_aiCredits',
                              style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.bold, fontSize: 18)),
                        ),
                        Divider(height: 1, color: AppTheme.divider),
                        SwitchListTile(
                          title: Text('Offer after each drawing', style: TextStyle(color: AppTheme.inkText)),
                          subtitle: Text('You can always skip. Only what you choose is sent to the AI, when you tap Create',
                              style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                          value: _aiConsent,
                          activeThumbColor: AppTheme.getPrimaryColor(_selectedTheme),
                          onChanged: (v) {
                            setState(() => _aiConsent = v);
                            _settingsService.setAiConsent(v);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 40),

              // Version info footer
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Center(
                  child: Text(
                    '${Flavor.appName} v2.0',
                    style: TextStyle(color: _selectedTheme == AppVisualTheme.blueNeon ? Colors.white24 : Colors.black26, fontSize: 12),
                  ),
                ),
              ),
              
              const SizedBox(height: 100), // Extra space for bottom nav
            ],
          ),
          ))
        ),
      ),
    );
  }
}
