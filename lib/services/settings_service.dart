import '../config/plus_access.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/visual_theme.dart';
import '../models/drawing_level.dart';
import '../config/flavor.dart';

/// Whether Mind Art offers its Neon Glow look beside Paper (back on 31 Dec
/// 2026: user); false hides it and falls back to Paper.
const kNeonGlowOffered = true;

/// Service for managing app settings with local persistence
class SettingsService {
  static final SettingsService _instance = SettingsService._internal();
  factory SettingsService() => _instance;
  SettingsService._internal();

  SharedPreferences? _prefs;
  
  static const String _keyGender = 'gender_preference';
  static const String _keyTheme = 'visual_theme';
  static const String _keyLook = 'inner_lands_look';
  static const String _keyDrawingLevel = 'drawing_level';
  static const String _defaultGender = 'woman';
  
  /// Initialize the settings service - must be called before use
  /// How long AI images have been taking (seconds; a running average), for
  /// the progress shown while one is made.
  double getAiSeconds() => _prefs?.getDouble('ai_seconds') ?? 25;
  Future<void> noteAiSeconds(double s) async {
    final avg = getAiSeconds() * 0.6 + s.clamp(3, 180) * 0.4;
    await _prefs?.setDouble('ai_seconds', avg);
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  /// Get the current gender preference ('man' or 'woman')
  String getGender() {
    return _prefs?.getString(_keyGender) ?? _defaultGender;
  }

  /// Set the gender preference
  Future<void> setGender(String gender) async {
    if (gender != 'man' && gender != 'woman') {
      throw ArgumentError('Gender must be either "man" or "woman"');
    }
    await _prefs?.setString(_keyGender, gender);
  }

  /// Inner Lands' look (Settings): Space unless Paper was chosen.
  /// (Paper and Deep Blue are part of Plus: without it, Space; the choice
  /// is kept for when Plus is back.)
  InnerLandsLook getLook() {
    final chosen = InnerLandsLook.values.asNameMap()[_prefs?.getString(_keyLook)] ?? InnerLandsLook.space;
    return chosen == InnerLandsLook.space || PlusAccess.open ? chosen : InnerLandsLook.space;
  }

  Future<void> setLook(InnerLandsLook look) async {
    await _prefs?.setString(_keyLook, look.name);
  }

  /// Get the current visual theme: Paper (pencil) or Neon Glow (blueNeon).
  AppVisualTheme getTheme() {
    // Inner Lands: Space (Neon Glow, in deep space) or Paper (pencil)
    if (Flavor.isInnerLands) return getLook() == InnerLandsLook.paper ? AppVisualTheme.pencil : AppVisualTheme.blueNeon;
    // Mind Art: Paper unless Neon Glow is chosen
    if (!kNeonGlowOffered) return AppVisualTheme.pencil;
    final name = _prefs?.getString(_keyTheme);
    return name == AppVisualTheme.blueNeon.name ? AppVisualTheme.blueNeon : AppVisualTheme.pencil;
  }

  /// How much the drawing tools offer; Standard unless chosen.
  DrawingLevel getDrawingLevel() {
    final level = DrawingLevel.values.asNameMap()[_prefs?.getString(_keyDrawingLevel)];
    return level != null && level.available ? level : DrawingLevel.standard;
  }

  Future<void> setDrawingLevel(DrawingLevel level) async {
    await _prefs?.setString(_keyDrawingLevel, level.name);
  }

  static const String _keyAiConsent = 'ai_enhance_consent';

  /// Whether the person agreed to send drawings to the AI (asked once).
  bool getAiConsent() => _prefs?.getBool(_keyAiConsent) ?? false;

  Future<void> setAiConsent(bool value) async {
    await _prefs?.setBool(_keyAiConsent, value);
  }

  /// Set the visual theme (Paper or Neon Glow)
  Future<void> setTheme(AppVisualTheme theme) async {
    final t = theme == AppVisualTheme.blueNeon ? AppVisualTheme.blueNeon : AppVisualTheme.pencil;
    await _prefs?.setString(_keyTheme, t.name);
  }
}
