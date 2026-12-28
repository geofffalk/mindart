import '../config/plus_access.dart';
import '../config/flavor.dart';
import 'package:flutter/material.dart';
import '../models/drawing_level.dart';
import '../config/theme.dart';
import '../services/settings_service.dart';
import '../services/purchases_service.dart';
import 'plus_screen.dart';
import '../services/ai_enhance_service.dart';
import '../widgets/sign_in_sheet.dart';
import 'glass_preview_screen.dart';
import 'paper_preview_screen.dart';
import '../models/visual_theme.dart';
import '../glasses/glasses.dart';
import '../widgets/glasses_card.dart';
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

  bool _aiUnlimited = false;
  bool _aiPlus = false;

  /// Asks the server only when someone is signed in.
  Future<void> _loadAiCredits() async {
    final ai = AiEnhanceService.instance;
    if (ai == null || ai.account.value?.ready != true) {
      if (mounted) setState(() => _aiCredits = null);
      return;
    }
    try {
      final c = await ai.credits();
      if (mounted) {
        setState(() {
          _aiCredits = c;
          _aiUnlimited = ai.unlimited;
          _aiPlus = ai.plus;
        });
      }
    } catch (_) {
      // offline: shown as a dash
    }
  }

  Future<void> _signIn() async {
    final ai = AiEnhanceService.instance!;
    if (await ensureSignedIn(context, ai)) await _loadAiCredits();
  }

  Future<void> _signOut() async {
    await AiEnhanceService.instance!.signOut();
    await _loadAiCredits();
  }

  /// Both stores require a way to delete the account from inside the app.
  Future<void> _deleteAccount() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete your account?', style: TextStyle(color: AppTheme.inkText)),
        content: Text(
          'Your account, credits and AI history on our server are deleted. This can\'t be undone. '
          'Drawings and images on this phone stay. A subscription must be cancelled in your app store.',
          style: TextStyle(color: AppTheme.inkTextSoft),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Delete', style: TextStyle(color: AppTheme.accent))),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await AiEnhanceService.instance!.deleteAccount();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your account has been deleted')));
      }
    } on AiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    await _loadAiCredits();
  }

  Widget _accountRows() {
    final ai = AiEnhanceService.instance!;
    return ValueListenableBuilder<AiAccount?>(
      valueListenable: ai.account,
      builder: (context, account, _) {
        final soft = TextStyle(color: AppTheme.inkTextSoft, fontSize: 12);
        if (account == null || !account.ready) {
          return ListTile(
            leading: Icon(Icons.person_outline, color: AppTheme.primary),
            title: Text('Sign in', style: TextStyle(color: AppTheme.inkText)),
            subtitle: Text('Google, Apple or email, to use AI enhance', style: soft),
            trailing: Icon(Icons.chevron_right, color: AppTheme.inkTextSoft),
            onTap: _signIn,
          );
        }
        return Column(
          children: [
            ListTile(
              leading: Icon(Icons.person_outline, color: AppTheme.primary),
              title: Text(account.email ?? 'Signed in', style: TextStyle(color: AppTheme.inkText)),
              subtitle: Text(switch (account.provider) {
                'google.com' => 'Signed in with Google',
                'apple.com' => 'Signed in with Apple',
                _ => 'Signed in with email',
              }, style: soft),
              trailing: TextButton(
                onPressed: _signOut,
                child: Text('Sign out', style: TextStyle(color: AppTheme.inkText)),
              ),
            ),
            Divider(height: 1, color: AppTheme.divider),
            ListTile(
              leading: Icon(Icons.delete_outline, color: AppTheme.inkTextSoft),
              title: Text('Delete account', style: TextStyle(color: AppTheme.inkTextSoft)),
              onTap: _deleteAccount,
            ),
          ],
        );
      },
    );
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

  /// Inner Lands: Space or Paper; restyles the whole app.
  void _onLookChanged(InnerLandsLook? value) {
    if (value == null || value == _settingsService.getLook()) return;
    _settingsService.setLook(value).then((_) {
      markStyleChanged();
      applyStyle(_settingsService.getTheme());
    });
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

              // Appearance (Mind Art only: InnerLands is always Neon; and
              // hidden while Mind Art offers only Paper)
              if (!Flavor.isInnerLands && kNeonGlowOffered) ...[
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

              ],
              // Inner Lands' look: Space or Paper
              if (Flavor.isInnerLands) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  child: Text(
                    'Look',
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
                        for (final (look, name, blurb) in const [
                          (InnerLandsLook.space, 'Space', 'A glass figure in deep space, with drifting mist'),
                          (InnerLandsLook.paper, 'Paper', 'A dotted figure on handmade paper, with watercolour'),
                          (InnerLandsLook.water, 'Deep Blue', 'The glass figure in deep, clear blue water'),
                        ]) ...[
                          RadioListTile<InnerLandsLook>(
                            key: ValueKey('look-${look.name}'),
                            title: Text(name, style: TextStyle(color: AppTheme.inkText)),
                            subtitle: Text(look == InnerLandsLook.space || PlusAccess.open ? blurb : '$blurb · with Plus',
                                style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                            value: look,
                            groupValue: _settingsService.getLook(),
                            // Paper and Deep Blue are part of Plus
                            onChanged: look == InnerLandsLook.space || PlusAccess.open
                                ? _onLookChanged
                                : (_) => openPlus(context).then((_) => mounted ? setState(() {}) : null),
                            activeColor: AppTheme.getPrimaryColor(_selectedTheme),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          if (look != InnerLandsLook.water) Divider(height: 1, color: AppTheme.divider),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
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
                      for (final level in DrawingLevel.values.where((l) => l.offered)) ...[
                        RadioListTile<DrawingLevel>(
                          title: Text(level.displayName,
                              style: TextStyle(
                                  color: level.available ? AppTheme.inkText : AppTheme.inkTextMuted)),
                          subtitle: Text(level.available ? level.blurb : '${level.blurb} · with Plus',
                              style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                          value: level,
                          groupValue: _drawingLevel,
                          onChanged: level.available
                              ? (v) {
                                  if (v == null) return;
                                  setState(() => _drawingLevel = v);
                                  _settingsService.setDrawingLevel(v);
                                }
                              // part of Plus: tapping it offers Plus
                              : (_) => openPlus(context).then((_) => mounted ? setState(() {}) : null),
                          activeColor: AppTheme.getPrimaryColor(_selectedTheme),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        if (level != DrawingLevel.values.lastWhere((l) => l.offered))
                          Divider(height: 1, color: AppTheme.divider),
                      ],
                    ],
                  ),
                ),
              ),

              // the BreathSense glasses: on or off, live readings and checks
              if (Glasses.instance != null) ...[
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  child: Text(
                    'BreathSense glasses',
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
                  child: const Material(type: MaterialType.transparency, child: GlassesSettings()),
                ),
              ],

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
                          trailing: Text(_aiUnlimited ? 'Unlimited' : _aiCredits == null ? '–' : '$_aiCredits',
                              style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.bold, fontSize: 18)),
                        ),
                        // Plus: more images (Inner Lands, when purchases are set up)
                        if (PurchasesService.instance != null && !_aiUnlimited) ...[
                          Divider(height: 1, color: AppTheme.divider),
                          ListTile(
                            leading: Icon(Icons.workspace_premium_outlined, color: AppTheme.primary),
                            title: Text('Inner Lands Plus', style: TextStyle(color: AppTheme.inkText)),
                            subtitle: Text(_aiPlus ? 'Active: 40 images a month' : '40 images a month, and top-ups',
                                style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                            trailing: Icon(Icons.chevron_right, color: AppTheme.inkTextSoft),
                            onTap: () async {
                              if (await openPlus(context)) _loadAiCredits();
                            },
                          ),
                        ],
                        Divider(height: 1, color: AppTheme.divider),
                        _accountRows(),
                        Divider(height: 1, color: AppTheme.divider),
                        SwitchListTile(
                          // (AI enhance is never offered by itself now: this is the
                          // agreement to use it, asked the first time otherwise)
                          title: Text('Allow AI enhance', style: TextStyle(color: AppTheme.inkText)),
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

              // temporary: the InnerLands glass figure preview
              if (Flavor.isInnerLands) ...[
                const SizedBox(height: 20),
                Center(
                  child: TextButton.icon(
                    icon: Icon(Icons.auto_awesome, color: AppTheme.primary),
                    label: Text('Glass figure preview', style: TextStyle(color: AppTheme.inkText)),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const GlassPreviewScreen())),
                  ),
                ),
                Center(
                  child: TextButton.icon(
                    icon: Icon(Icons.water_drop_outlined, color: AppTheme.primary),
                    label: Text('Paper figure preview', style: TextStyle(color: AppTheme.inkText)),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const PaperPreviewScreen())),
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
