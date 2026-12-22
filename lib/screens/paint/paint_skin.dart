import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../config/flavor.dart';
import '../../config/theme.dart';

/// How the drawing screen looks: the apps' own look (ink and paper, or Neon
/// Glow's soft white on night blue, following [AppTheme]), or Inner
/// Beasties' soft, rounded, puffy buttons on its own paper (user). Every
/// look decision of the drawing screen is here; what it can do is
/// [PaintFeatures].
class PaintSkin {
  const PaintSkin._({required this.puffy});

  /// The skin for the app in use.
  static PaintSkin get current => Flavor.isKids ? kids : app;

  static const app = PaintSkin._(puffy: false);
  static const kids = PaintSkin._(puffy: true);

  /// Inner Beasties' soft, rounded buttons ([Puffy], [PuffyButton]) in place
  /// of the apps' flat ones.
  final bool puffy;

  /// Inner Beasties' go colour (the chosen tool, Save's neighbour, a voice
  /// note there).
  static const _go = Color(0xFFFF6B4A);

  /// Icons and words on the chrome.
  Color get ink => puffy ? const Color(0xFF2A2433) : AppTheme.isNeon ? const Color(0xFFD3DEE9) : AppTheme.primary;

  /// The chosen tool's fill.
  Color get selectedFill => puffy ? _go : AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.16) : AppTheme.primary;
  Color get selectedBorder => AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.55) : AppTheme.primary;

  /// Something switched on (a voice note recorded, a chosen pill).
  Color get go => _go;

  /// Behind the sheet: a plain frame (Inner Beasties: its own paper shows
  /// through).
  Color get frame => puffy ? Colors.transparent : (AppTheme.isNeon ? const Color(0xFF0B111B) : const Color(0xFFF4F1EA));

  /// The tools' panels.
  Color get panel => puffy ? const Color(0xFFF5F9FD) : AppTheme.surface;

  /// A quiet (not chosen) puffy button.
  Color get quiet => const Color(0xFFEDF3F9);

  SystemUiOverlayStyle get statusBar =>
      puffy ? SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent) : AppTheme.statusBarStyle;

  /// The top bar: taller for the round buttons; no title (its name was
  /// always cut short there).
  double? get toolbarHeight => puffy ? 62 : null;
  double? get leadingWidth => puffy ? 64 : null;
  bool get showsTitle => !puffy;

  /// The sheet's corners (its shadow, and the paper inside).
  double get sheetRadius => puffy ? 26 : 10;
  double get paperRadius => puffy ? 24 : 8;

  /// A panel's heading (Inner Beasties: its own rounded font), else [fallback].
  TextStyle? heading(TextStyle? fallback) =>
      puffy ? GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.w700, color: ink) : fallback;
}
