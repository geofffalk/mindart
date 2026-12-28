import 'package:flutter/material.dart';

/// The app's dark palette (user, 15 Nov 2026: the whole app dark, to match the graphs' dark card). Use these rather
/// than literal colours so the screens stay consistent.
class AppColors {
  static const Color bg = Color(0xFF10101C);         // Scaffold
  static const Color card = Color(0xFF1A1A2E);       // The graphs' card; panels and settings groups
  static const Color cardHi = Color(0xFF242440);     // A raised element on a card (selected chips, fields)
  static const Color border = Color(0x26FFFFFF);
  static const Color text = Color(0xFFE8EAF2);
  static const Color muted = Color(0xFF9AA0B4);      // Secondary text (as the vitals panel's)
  static const Color faint = Color(0xFF5F6478);      // Disabled
  static const Color accent = Color(0xFF26C6DA);     // Cyan: switches, sliders, radios, buttons
  static const Color info = Color(0xFF4FC3F7);       // Status: connected / information
  static const Color infoBg = Color(0x1A4FC3F7);
  static const Color warn = Color(0xFFFFB74D);       // Status: not worn, not found
  static const Color warnBg = Color(0x1AFFB74D);
  static const Color good = Color(0xFF81C784);
  static const Color bad = Color(0xFFE57373);

  static ThemeData theme() {
    final base = ThemeData.dark();
    return base.copyWith(
      colorScheme: const ColorScheme.dark(
        primary: accent,
        secondary: accent,
        surface: card,
        onSurface: text,
      ),
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      cardColor: card,
      dividerColor: border,
      dialogTheme: const DialogThemeData(backgroundColor: card),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: text,
        elevation: 0,
        iconTheme: IconThemeData(color: text),
      ),
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: accent.withValues(alpha: 0.25),
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : muted),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? accent.withValues(alpha: 0.4) : cardHi),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : muted),
      ),
      snackBarTheme: const SnackBarThemeData(backgroundColor: cardHi, contentTextStyle: TextStyle(color: text)),
    );
  }
}
