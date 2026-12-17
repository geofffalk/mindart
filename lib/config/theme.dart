import 'flavor.dart';
import 'paper_stock.dart';
import '../widgets/space_backdrop.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/visual_theme.dart';

/// MindArt 2026 Theme Configuration
/// Dark, calming, meditational aesthetic with proper contrast
class AppTheme {
  AppTheme._();

  // ============================================
  // 2026 Dark Palette - Calm, Readable
  // ============================================
  
  // ============================================
  // Themes Palettes
  // ============================================

  /// Returns the background color for a specific theme
  static Color getBackgroundColor(AppVisualTheme theme) {
    switch (theme) {
      case AppVisualTheme.blueNeon:
        return const Color(0xFF0A0F18);
      case AppVisualTheme.sketchbook:
        return const Color(0xFFF7F1E3);
      case AppVisualTheme.pencil:
        return Look.paper ? ThemePaper.colour : const Color(0xFFF6F3EC);
      case AppVisualTheme.childlike:
        return Colors.white;
    }
  }

  /// Returns the surface color for a specific theme
  static Color getSurfaceColor(AppVisualTheme theme) {
    switch (theme) {
      case AppVisualTheme.blueNeon:
        return const Color(0xFF121B29);
      case AppVisualTheme.sketchbook:
        return const Color(0xFFD1CCC0);
      case AppVisualTheme.pencil:
        return const Color(0xFFFFFDF8);
      case AppVisualTheme.childlike:
        return const Color(0xFFF1F5F9);
    }
  }

  /// Returns the primary color for a specific theme
  static Color getPrimaryColor(AppVisualTheme theme) {
    switch (theme) {
      case AppVisualTheme.blueNeon:
        return const Color(0xFF5CE1F0); // neon cyan
      case AppVisualTheme.sketchbook:
        return const Color(0xFF1E375A); // Darker Blue for "Sketchbook"
      case AppVisualTheme.pencil:
        return const Color(0xFF2C4C70); // Blue-ish Graphite for "Pencil"
      case AppVisualTheme.childlike:
        return const Color(0xFFFF4757);
    }
  }

  /// The style in use: Paper (pencil) or Neon Glow (blueNeon).
  static AppVisualTheme current = AppVisualTheme.pencil;
  static bool get isNeon => current == AppVisualTheme.blueNeon;

  /// The background texture for the current style: handmade paper (Paper)
  /// or a faint grid with glows (Neon Glow). Each comes in a portrait and a
  /// landscape version with the same grain, so a wide screen isn't an
  /// enlarged portrait sheet. Depends on the orientation, so callers rebuild
  /// with the right one when the device rotates.
  /// The style's background image (none in Inner Lands: its pages show the
  /// drifting space backdrop, lib/widgets/space_backdrop.dart).
  static String get backdropName => isNeon ? 'neon_backdrop' : 'paper_texture';

  static DecorationImage? paperTextureFor(BuildContext context) {
    if (Look.glass) return null;
    // Inner Beasties: smooth paper with a fine, faint tooth (user: subtler
    // and finer than Mind Art's), one grain pixel to a screen pixel
    if (Flavor.isKids) {
      return DecorationImage(
        image: const AssetImage('assets/kids/paper/fine.png'),
        repeat: ImageRepeat.repeat,
        fit: BoxFit.none,
        alignment: Alignment.topLeft,
        scale: MediaQuery.devicePixelRatioOf(context),
      );
    }
    // Inner Lands on Paper: the chosen paper's grain, tiled over its colour
    if (Look.paper) {
      return DecorationImage(
        image: const AssetImage(ThemePaper.grain),
        repeat: ImageRepeat.repeat,
        fit: BoxFit.none,
        alignment: Alignment.topLeft,
        // one grain pixel to a screen pixel (the paper's real tooth)
        scale: MediaQuery.devicePixelRatioOf(context),
      );
    }
    final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
    final name = backdropName;
    return DecorationImage(
      image: AssetImage('assets/images/$name${wide ? '_landscape' : ''}.png'),
      fit: BoxFit.cover,
    );
  }

  /// Solid status bar matching the nav bar, with icons that read on it.
  static SystemUiOverlayStyle get statusBarStyle => (isNeon
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark)
      .copyWith(statusBarColor: surface);

  /// The drawing sheet's colour.
  static Color get sheet => isNeon ? const Color(0xFF0F1622) : const Color(0xFFFFFDF8);

  /// The figure's line colour: graphite ink on paper, neon cyan in the dark.
  static Color get figureInk => isNeon ? const Color(0xFF6FE7F5) : const Color(0xFF2B3340);

    /// Returns the background gradient for a specific theme
  static LinearGradient getBackgroundGradient(AppVisualTheme theme) {
    // Inner Lands in Space: the page shows the drifting space backdrop through
    if (Look.glass) {
      return const LinearGradient(colors: [Colors.transparent, Colors.transparent]);
    }
    // on Paper: the chosen paper's colour, a touch deeper at the foot
    if (Look.paper) {
      const c = ThemePaper.colour;
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [c, Color.lerp(c, const Color(0xFF6B5A44), 0.05)!],
      );
    }
    switch (theme) {
      case AppVisualTheme.blueNeon:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF111A28), Color(0xFF070A11)], // night blue
        );
      case AppVisualTheme.sketchbook:
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFFF7F1E3), const Color(0xFFE5DECF)],
        );
      case AppVisualTheme.pencil:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF8F6F1), Color(0xFFEDE8DE)], // warm drawing paper
        );
      case AppVisualTheme.childlike:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color(0xFFF5F6FA)],
        );
    }
  }

  // Base colours follow the current style (Paper or Neon Glow).
  static Color get background => isNeon ? const Color(0xFF0A0F18) : const Color(0xFFF6F3EC);
  static Color get surface => isNeon ? const Color(0xFF121B29) : const Color(0xFFFFFDF8);
  static Color get card => surface;
  static Color get primary => isNeon ? const Color(0xFF5CE1F0) : const Color(0xFF2C4C70);
  static Color get primaryLight => isNeon ? const Color(0xFF9AF0FA) : const Color(0xFF4A6C92);
  static Color get primaryDark => isNeon ? const Color(0xFF1C8FA0) : const Color(0xFF1F3654);
  /// The call to action (paintbrush): crimson on paper, neon pink in the dark.
  static Color get accent => isNeon ? const Color(0xFFFF3D8B) : const Color(0xFFB3233B);
  static Color get accentLight => isNeon ? const Color(0xFFFF6FA9) : const Color(0xFFC8364E);
  // Text: ink on paper; cool light tones in the dark.
  static Color get inkText => isNeon ? const Color(0xFFE8F3FA) : const Color(0xFF243B58);
  static Color get inkTextSoft => isNeon ? const Color(0xFFA9BED0) : const Color(0xFF576981);
  static Color get inkTextMuted => isNeon ? const Color(0xFF6E8497) : const Color(0xFF8592A3);
  static Color get textPrimary => inkText;
  static Color get textSecondary => inkTextSoft;
  static Color get textTertiary => inkTextMuted;
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static Color get divider => isNeon ? const Color(0x1FFFFFFF) : const Color(0x1F000000);
  static const Color error = Color(0xFFB3233B);
  static const Color success = Color(0xFF3E7D5A);

  // Legacy names, mapped onto the same palette
  static Color get calmBlue => primary;
  static Color get primaryMedium => surface;
  static Color get highlight => accent;
  static const Color warmGold = Color(0xFFC79A3B);
  static const Color softPurple = Color(0xFF6A5A8C);

  // ============================================
  // Gradients
  // ============================================
  
  static const LinearGradient sunriseGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2D1B3D), Color(0xFF1E293B), Color(0xFF0F1419)],
  );
  
  static const LinearGradient sageGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1A3A3A), Color(0xFF1E3A5F), Color(0xFF0F1419)],
  );
  
  static const LinearGradient skyGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1A2332), Color(0xFF152638), Color(0xFF0F1419)],
  );
  
  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1A2332), Color(0xFF0F1419)],
  );

  // ============================================
  // Theme Data
  // ============================================
  
  static ThemeData getThemeData(AppVisualTheme visualTheme) {
    final isDark = visualTheme == AppVisualTheme.blueNeon;
    final bgColor = getBackgroundColor(visualTheme);
    final surfaceColor = getSurfaceColor(visualTheme);
    final primaryColor = getPrimaryColor(visualTheme);
    final textColor = isDark ? const Color(0xFFF1F5F9) : inkText;
    final secondaryTextColor = isDark ? const Color(0xFFCBD5E1) : inkTextSoft;

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      primaryColor: primaryColor,
      // Inner Lands: pages are see-through over the drifting space backdrop,
      // which each page carries in its transition (SpaceBackdrop)
      scaffoldBackgroundColor: Look.glass ? Colors.transparent : bgColor,
      pageTransitionsTheme: Look.glass
          ? const PageTransitionsTheme(builders: {
              TargetPlatform.android: SpaceBackdropTransitionsBuilder(ZoomPageTransitionsBuilder()),
              TargetPlatform.iOS: SpaceBackdropTransitionsBuilder(CupertinoPageTransitionsBuilder()),
            })
          : null,
      
      colorScheme: isDark 
        ? ColorScheme.dark(
            primary: primaryColor,
            surface: surfaceColor,
            onSurface: textColor,
          )
        : ColorScheme.light(
            primary: primaryColor,
            surface: surfaceColor,
            onSurface: textColor,
          ),
      
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.outfit(
          fontSize: 20,
          fontWeight: FontWeight.w500,
          color: textColor,
        ),
        iconTheme: IconThemeData(color: textColor),
      ),
      
      textTheme: _buildTextTheme(textColor, secondaryTextColor),
      
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: isDark ? Colors.white : Colors.white,
          shape: const StadiumBorder(),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
      ),
      
      cardTheme: CardThemeData(
        color: surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }

  // ============================================
  // Text Theme - Outfit for headers, Inter for body
  // ============================================
  
  static TextTheme _buildTextTheme(Color primaryText, Color secondaryText) {
    return TextTheme(
      displayLarge: GoogleFonts.outfit(fontSize: 32, fontWeight: FontWeight.bold, color: primaryText),
      displayMedium: GoogleFonts.outfit(fontSize: 28, fontWeight: FontWeight.w600, color: primaryText),
      displaySmall: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.w600, color: primaryText),
      headlineLarge: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.w600, color: primaryText),
      headlineMedium: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.w500, color: primaryText),
      bodyLarge: GoogleFonts.inter(fontSize: 16, color: primaryText),
      bodyMedium: GoogleFonts.inter(fontSize: 14, color: secondaryText),
    );
  }

  // ============================================
  // Custom Styles
  // ============================================
  
  /// Handwritten style for paint screen
  static TextStyle get handwrittenStyle => GoogleFonts.caveat(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );
  
  /// Section header style
  static TextStyle get sectionHeader => GoogleFonts.outfit(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );

  // ============================================
  // Shadows
  // ============================================
  
  /// Soft card shadow - 2026 style
  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: const Color(0xFF000000).withAlpha(10),  // 4% black
      blurRadius: 20,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: const Color(0xFF000000).withAlpha(5),   // 2% black
      blurRadius: 40,
      offset: const Offset(0, 8),
    ),
  ];
  
  /// Elevated shadow for floating elements
  static List<BoxShadow> get elevatedShadow => [
    BoxShadow(
      color: const Color(0xFF000000).withAlpha(15),
      blurRadius: 30,
      offset: const Offset(0, 10),
    ),
  ];
  
  /// Subtle inset shadow
  static List<BoxShadow> get insetShadow => [
    BoxShadow(
      color: const Color(0xFF000000).withAlpha(5),
      blurRadius: 10,
      offset: const Offset(0, 2),
      spreadRadius: -2,
    ),
  ];

  // ============================================
  // Decorations
  // ============================================
  
  /// Standard card decoration with shadow
  static BoxDecoration get cardDecoration => BoxDecoration(
    color: card,
    borderRadius: BorderRadius.circular(20),
    boxShadow: cardShadow,
  );
  
  /// Gradient card decoration
  static BoxDecoration get gradientCardDecoration => BoxDecoration(
    gradient: sageGradient,
    borderRadius: BorderRadius.circular(20),
    boxShadow: cardShadow,
  );
  
  /// Surface decoration (subtle background)
  static BoxDecoration get surfaceDecoration => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(16),
  );
  
  /// Toolbar/panel decoration
  static BoxDecoration get panelDecoration => BoxDecoration(
    color: card,
    borderRadius: BorderRadius.circular(16),
    boxShadow: elevatedShadow,
  );

  // ============================================
  // Animation Durations
  // ============================================
  
  static const Duration quickAnimation = Duration(milliseconds: 150);
  static const Duration normalAnimation = Duration(milliseconds: 300);
  static const Duration slowAnimation = Duration(milliseconds: 500);
  static const Duration breathAnimation = Duration(milliseconds: 4000);

  // ============================================
  // Spacing
  // ============================================
  
  static const double spacingXS = 4;
  static const double spacingS = 8;
  static const double spacingM = 16;
  static const double spacingL = 24;
  static const double spacingXL = 32;
  static const double spacingXXL = 48;

  // ============================================
  // Border Radius
  // ============================================
  
  static const double radiusS = 8;
  static const double radiusM = 12;
  static const double radiusL = 16;
  static const double radiusXL = 20;
  static const double radiusXXL = 24;
  static const double radiusFull = 999;
}
