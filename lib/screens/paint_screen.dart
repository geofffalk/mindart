import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import '../widgets/basic_colour_sheet.dart';
import '../services/settings_service.dart';
import '../models/drawing_level.dart';
import '../utils/drawing_image.dart';
import 'package:flutter/material.dart';
import '../config/flavor.dart';
import '../config/theme.dart';
import '../models/saved_session.dart';
import '../models/brush_settings.dart';
import '../services/database_service.dart';
import '../services/replay_store.dart';
import '../widgets/paint_canvas.dart';
import '../widgets/puffy.dart';
import '../widgets/swipe_away_corner.dart';
import '../widgets/tool_options.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../models/canvas_items.dart';
import '../models/stickers.dart';
import '../models/paper.dart';
import '../widgets/hsl_color_picker.dart';
import '../widgets/voice_notes_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:typed_data';
import '../services/ai_enhance_service.dart';
import 'enhance_screen.dart';

/// Paint screen for drawing during meditation
/// Ink and paper, matching the rest of the app.
// Neon: soft white icons, cyan only as a quiet highlight.
/// Inner Beasties: the same tools on its own soft, rounded buttons (user).
bool get _kids => Flavor.isKids;
const _kidsGo = Color(0xFFFF6B4A);
Color get _ink => _kids ? const Color(0xFF2A2433) : AppTheme.isNeon ? const Color(0xFFD3DEE9) : AppTheme.primary;
Color get _selFill =>
    _kids ? _kidsGo : AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.16) : AppTheme.primary;
Color get _selBorder =>
    AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.55) : AppTheme.primary;
Color get _paper => AppTheme.surface;
// plain frame around the sheet
/// The tools' colour until one is chosen (never black): a luminous cyan on
/// Neon Glow / Inner Lands' dark sheet, an ink blue on Paper.
Color get _defaultInk => AppTheme.isNeon ? const Color(0xFF7FE3FF) : const Color(0xFF2F5DA8);
Color get _chrome => AppTheme.isNeon ? const Color(0xFF0B111B) : const Color(0xFFF4F1EA);

/// What a saved drawing hands back to the meditation.
class PaintResult {
  /// The drawing as shown in the meditation (cropped, no sheet colour).
  final Uint8List? display;
  /// Its strokes and fills, to reopen it for editing.
  final CanvasSnapshot? canvas;
  /// Its voice notes, oldest first.
  final List<Uint8List> voiceNotes;
  /// False when a free drawing was closed unsaved: kept as a draft.
  final bool saved;
  /// The entry it was saved as (a renamed free drawing is a new entry).
  final int? savedAs;
  /// AI enhance was already used on this screen: don't offer it again.
  final bool enhanced;
  const PaintResult({this.display, this.canvas, this.voiceNotes = const [], this.saved = true, this.savedAs, this.enhanced = false});
}

class PaintScreen extends StatefulWidget {
  final int meditationId;
  final String meditationTitle;
  final int sessionTime;
  final int drawingIndex;
  final String? drawingName;

  /// Shown under the drawing (e.g. the zoomed-in part of the body being
  /// drawn on). Display only: it is not part of the saved drawing.
  final Widget? underlay;

  /// An earlier version of this drawing to carry on editing (going back in
  /// a meditation), and its voice notes.
  final CanvasSnapshot? initialCanvas;
  final List<Uint8List> initialVoiceNotes;

  /// A free drawing: closing it (✕ or Back) hands back what's there as a
  /// draft (saved: false) instead of losing it.
  final bool keepsDraft;

  /// Basic, Standard or Advanced tools; from Settings unless given.
  final DrawingLevel? level;

  /// A free drawing: saving asks for its title (starting from
  /// [meditationTitle], e.g. "My Drawing").
  final bool asksTitle;

  /// A free drawing already in the Journal, opened again: saving it under
  /// the same name replaces it (after asking); under a new name it becomes a
  /// new drawing, leaving the first as it was.
  final bool savedBefore;
  /// Opens with eyes closed (the sheet dark, the finger felt).
  final bool startEyesClosed;

  /// A picture to paint over (a Journal drawing with no editable copy:
  /// a meditation's drawing, an AI image): it's the sheet's base.
  final Uint8List? startFromImage;

  /// Shown small in the sheet's top-right corner while drawing (Inner
  /// Beasties: the beastie with its face and scribbles, for continuity).
  /// Display only: not part of the drawing, and taps pass through it.
  final Widget? corner;
  /// Basic: the colour in hand on opening (Inner Beasties: the pen they just
  /// scribbled with, user); null: the one last drawn with.
  final Color? startColour;

  const PaintScreen({
    super.key,
    required this.meditationId,
    required this.meditationTitle,
    required this.sessionTime,
    required this.drawingIndex,
    this.drawingName,
    this.underlay,
    this.initialCanvas,
    this.initialVoiceNotes = const [],
    this.keepsDraft = false,
    this.level,
    this.asksTitle = false,
    this.savedBefore = false,
    this.startEyesClosed = false,
    this.startFromImage,
    this.corner,
    this.startColour,
  });

  @override
  State<PaintScreen> createState() => _PaintScreenState();
}

class _PaintScreenState extends State<PaintScreen> with SingleTickerProviderStateMixin {
  final GlobalKey<PaintCanvasState> _canvasKey = GlobalKey();
  final DatabaseService _databaseService = DatabaseService();
  
  BrushSettings _brushSettings = BrushSettings.forStyle(BrushStyle.pen);
  // Each tool keeps its own settings (remembered between drawings).
  Color _penColor = _defaultInk;
  double _penOpacity = 1.0;
  double _penSize = BrushStyle.pen.defaultSize;
  BrushNib _penNib = BrushNib.pen;
  Color _fillColor = _defaultInk;
  // Basic tools: one colour (from a grid) and one of three sizes for all
  late final DrawingLevel _level = widget.level ?? SettingsService().getDrawingLevel();
  bool get _basic => _level == DrawingLevel.basic;
  /// Inner Lands' Standard: the paper in the top bar, no Eyes closed (user);
  /// Mind Art's Standard keeps both on the sheet, as before.
  bool get _standard => _level == DrawingLevel.standard && Flavor.isInnerLands;
  bool get _advanced => _level == DrawingLevel.advanced;
  // Advanced pen: smoothing and symmetry
  double _penSmoothing = 0;
  SymmetryMode _symmetry = SymmetryMode.off;
  late Color _basicColor = widget.startColour ?? _defaultInk;
  double _basicSize = kBasicSizes[1].$1;
  // Basic's Shapes tool: which shape, outlined or filled (in the colour)
  ShapeKind _basicShape = ShapeKind.circle;
  bool _basicShapeFilled = false;
  ShapeToolSettings get _basicShapeSettings =>
      ShapeToolSettings(kind: _basicShape, color: _basicColor, filled: _basicShapeFilled, strokeWidth: _basicSize);
  // the fill tool can fill with a photo from the phone instead of its colour
  bool _fillUsesPhoto = false;
  Uint8List? _fillPhotoBytes;
  ui.Image? _fillPhotoImage;
  double _fillOpacity = 1.0;
  double _eraserSize = BrushStyle.eraser.defaultSize;
  List<Color> _recentColors = []; // shared by all the tools
  TextToolSettings _textSettings = TextToolSettings(color: _defaultInk);
  ShapeToolSettings _shapeSettings = ShapeToolSettings(color: _defaultInk);
  bool _isSaving = false;
  Offset _toolbarPosition = const Offset(16, double.infinity); // Will be positioned at bottom
  double _lastScale = 1.0; // Track pinch gesture scale
  
  late List<Uint8List> _voiceNotes = List.of(widget.initialVoiceNotes); // kept when reopening a drawing

  @override
  void initState() {
    super.initState();
    // reopened while painted over an AI image: the rounds carry on
    final initial = widget.initialCanvas;
    if (initial?.base != null) {
      _lastRound = initial!.base!.png;
      _original = initial.enhanceOf;
    }
    // Load each tool's saved settings
    _loadToolSettings();
    final picture = widget.startFromImage;
    if (picture != null && widget.initialCanvas == null) {
      // once the sheet has its size
      Future<void>.delayed(const Duration(milliseconds: 60), () async {
        await _canvasKey.currentState?.paintOver(picture);
        _changedSinceSave = false;
        if (mounted) setState(() {});
      });
    }
    if (widget.startEyesClosed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeEyes();
      });
    }
  }

  bool? _fullscreenLandscape;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // landscape: hide the status bar so the sheet gets the full height
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    if (landscape != _fullscreenLandscape) {
      _fullscreenLandscape = landscape;
      if (landscape) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        _showSystemBars();
      }
    }
  }

  static void _showSystemBars() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    SystemChrome.setSystemUIOverlayStyle(AppTheme.statusBarStyle);
  }

  @override
  void dispose() {
    if (_fullscreenLandscape == true) _showSystemBars();
    _menu.dispose();
    super.dispose();
  }

  // ------------------------------------------------- Advanced: the overflow

  /// Advanced: Select, Layers, Paper and Eyes closed live behind one button
  /// at the canvas's corner; tapped, they cascade down beneath it.
  late final AnimationController _menu =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  bool get _menuOpen => _menu.status == AnimationStatus.forward || _menu.status == AnimationStatus.completed;

  void _toggleMenu() {
    _menuOpen ? _menu.reverse() : _menu.forward();
    setState(() {});
  }

  final _menuKey = GlobalKey();

  // crop (Advanced): choose a frame on the sheet; Done keeps it
  void _startCrop() {
    _canvasKey.currentState?.startCrop();
    setState(() {});
  }

  void _endCrop(void Function(PaintCanvasState c) how) {
    final c = _canvasKey.currentState;
    if (c == null) return;
    how(c);
    _changedSinceSave = true;
    setState(() {});
  }

  /// While choosing the crop: Remove crop (if there is one), Cancel, Done.
  Widget _cropBar() {
    final c = _canvasKey.currentState!;
    Widget pill(String label, VoidCallback onTap, {bool main = false}) => Material(
          color: main ? AppTheme.accent : _paper.withValues(alpha: 0.95),
          shape: StadiumBorder(side: BorderSide(color: _ink.withValues(alpha: main ? 0 : 0.25))),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Text(label,
                  style: TextStyle(
                      color: main ? Colors.white : _ink, fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
        );
    return Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
      if (c.crop != null) pill('Remove crop', () => _endCrop((c) => c.removeCrop())),
      pill('Cancel', () => _endCrop((c) => c.finishCrop(apply: false))),
      pill('Done', () => _endCrop((c) => c.finishCrop(apply: true)), main: true),
    ]);
  }

  /// How far the sheet is lifted now (it slides up while text is typed
  /// behind the keyboard).
  double _lifted = 0;

  /// How far to lift the sheet: enough that the text being typed sits clear
  /// above the keyboard (none when not typing).
  double _sheetLift(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final typing = _canvasKey.currentState?.typingRect;
    if (keyboard <= 0 || typing == null) return 0;
    final clearOf = MediaQuery.sizeOf(context).height - keyboard - 24;
    // (its place before the lift: the rect is measured where it is now)
    return math.max(0.0, typing.bottom + _lifted - clearOf);
  }

  void _closeMenu() {
    if (!_menuOpen) return;
    _menu.reverse();
    setState(() {});
  }

  void _fromMenu(VoidCallback action) {
    _menu.reverse();
    action();
  }

  Widget _overflowMenu() {
    final selecting = _brushSettings.style == BrushStyle.select;
    final items = <(Widget, String, VoidCallback, bool)>[
      (
        CustomPaint(size: const Size(20, 20), painter: _LassoGlyph(selecting ? Colors.white : _ink)),
        'Select',
        () => _applyTool(selecting ? BrushStyle.pen : BrushStyle.select),
        selecting,
      ),
      (Icon(Icons.layers_outlined, size: 20, color: _ink), 'Layers', _openLayers, false),
      (Icon(Icons.crop, size: 20, color: _ink), 'Crop', _startCrop, false),
      (_PaperSwatch(ground: _ground, size: 18, sheet: AppTheme.sheet, ink: _ink), 'Paper', _choosePaper, false),
      (Icon(Icons.visibility_off_outlined, size: 20, color: _ink), 'Eyes closed', _closeEyes, false),
    ];
    return AnimatedBuilder(
      animation: _menu,
      builder: (context, _) => Column(
        key: _menuKey,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 8,
        children: [
          _cornerButton(
            icon: Icons.more_horiz,
            tooltip: 'More',
            // shows when the lasso is in use, so it's clear what's on
            selected: selecting && !_menuOpen,
            glyph: selecting && !_menuOpen
                ? (c) => CustomPaint(size: const Size(22, 22), painter: _LassoGlyph(c))
                : (c) => Transform.rotate(
                      angle: _menu.value * math.pi / 2,
                      child: Icon(_menu.value > 0.5 ? Icons.close : Icons.more_horiz, size: 22, color: c),
                    ),
            onTap: _toggleMenu,
          ),
          // each falls into place a moment after the one above
          for (final (i, (icon, label, action, on)) in items.indexed)
            if (_menu.value > 0)
              () {
                final k = Curves.easeOutBack.transform(
                    ((_menu.value - i * 0.12) / (1 - 3 * 0.12)).clamp(0.0, 1.0));
                return Opacity(
                  opacity: k.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, -24 * (1 - k)),
                    child: Material(
                      color: on ? _selFill : _paper,
                      shape: StadiumBorder(side: BorderSide(color: _ink.withValues(alpha: on ? 0 : 0.2))),
                      elevation: 2,
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => _fromMenu(action),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          child: Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                            icon,
                            Text(label,
                                style: TextStyle(
                                    color: on ? Colors.white : _ink, fontSize: 14, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                );
              }(),
        ],
      ),
    );
  }

  
  /// Once: the colours saved before tools started in a colour of their own
  /// were plain black (the old default, saved for every tool whenever any
  /// setting changed): forget those, and the old shared colour, so each
  /// tool starts in the default again. Colours actually chosen are kept.
  static Future<void> _forgetOldBlack(SharedPreferences prefs) async {
    const done = 'tool_colours_v2';
    if (prefs.getBool(done) ?? false) return;
    const black = 0xFF000000;
    // the old single colour, if one was really chosen, goes to the pen
    // and fill (as it used to seed them)
    final legacy = prefs.getInt('brush_color');
    if (legacy != null && legacy != black) {
      for (final k in const ['pen_color', 'fill_color']) {
        if (!prefs.containsKey(k)) await prefs.setInt(k, legacy);
      }
    }
    await prefs.remove('brush_color');
    for (final k in const ['pen_color', 'fill_color', 'basic_color', 'text_color', 'shape_color']) {
      if (prefs.getInt(k) == black) await prefs.remove(k);
    }
    final recent = prefs.getStringList('recent_colors');
    if (recent != null) {
      await prefs.setStringList('recent_colors', [for (final v in recent) if (int.tryParse(v) != black) v]);
    }
    await prefs.setBool(done, true);
  }

  Future<void> _loadToolSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await _forgetOldBlack(prefs);
    Color? c(String k) {
      final v = prefs.getInt(k);
      return v == null ? null : Color(v);
    }
    if (!mounted) return;
    setState(() {
      _penColor = c('pen_color') ?? _penColor;
      _penOpacity = prefs.getDouble('pen_opacity') ?? _penOpacity;
      _penSize = prefs.getDouble('pen_size') ?? _penSize;
      _penNib = BrushNib.values.asNameMap()[prefs.getString('pen_nib')] ?? _penNib;
      _penSmoothing = prefs.getDouble('pen_smoothing') ?? _penSmoothing;
      _symmetry = SymmetryMode.values.asNameMap()[prefs.getString('pen_symmetry')] ?? _symmetry;
      _fillColor = c('fill_color') ?? _fillColor;
      _fillOpacity = prefs.getDouble('fill_opacity') ?? _fillOpacity;
      _eraserSize = prefs.getDouble('eraser_size') ?? _eraserSize;
      final bc = prefs.getInt('basic_color');
      _basicColor = widget.startColour ?? (bc == null ? _basicColor : Color(bc));
      _basicSize = prefs.getDouble('basic_size') ?? _basicSize;
      final tc = prefs.getInt('text_color'), sc = prefs.getInt('shape_color');
      _textSettings = _textSettings.copyWith(
        color: tc == null ? null : Color(tc),
        opacity: prefs.getDouble('text_opacity'),
        size: prefs.getDouble('text_size'),
        font: TextFont.values.asNameMap()[prefs.getString('text_font')],
        bold: prefs.getBool('text_bold'),
        italic: prefs.getBool('text_italic'),
      );
      _shapeSettings = _shapeSettings.copyWith(
        kind: switch (ShapeKind.values.asNameMap()[prefs.getString('shape_kind')]) {
          final k? when !k.isSticker || _kids => k,
          _ => null,
        },
        color: sc == null ? null : Color(sc),
        opacity: prefs.getDouble('shape_opacity'),
        filled: prefs.getBool('shape_filled'),
        strokeWidth: prefs.getDouble('shape_width'),
      );
      _recentColors = (prefs.getStringList('recent_colors') ?? [])
          .map((v) => Color(int.parse(v)))
          .toList();
    });
    _applyTool(_brushSettings.style);
  }

  Future<void> _saveToolSettings() async {
    final prefs = await SharedPreferences.getInstance();
    // a tool's colour is kept only once one is chosen: a default isn't
    // pinned (it follows the style, and may change)
    Future<void> colour(String key, Color c) =>
        c.toARGB32() == _defaultInk.toARGB32() ? prefs.remove(key) : prefs.setInt(key, c.toARGB32());
    await colour('pen_color', _penColor);
    await prefs.setDouble('pen_opacity', _penOpacity);
    await prefs.setDouble('pen_size', _penSize);
    await prefs.setString('pen_nib', _penNib.name);
    await prefs.setDouble('pen_smoothing', _penSmoothing);
    await prefs.setString('pen_symmetry', _symmetry.name);
    await colour('fill_color', _fillColor);
    await prefs.setDouble('fill_opacity', _fillOpacity);
    await prefs.setDouble('eraser_size', _eraserSize);
    await colour('basic_color', _basicColor);
    await prefs.setDouble('basic_size', _basicSize);
    await colour('text_color', _textSettings.color);
    await prefs.setDouble('text_opacity', _textSettings.opacity);
    await prefs.setDouble('text_size', _textSettings.size);
    await prefs.setString('text_font', _textSettings.font.name);
    await prefs.setBool('text_bold', _textSettings.bold);
    await prefs.setBool('text_italic', _textSettings.italic);
    await prefs.setString('shape_kind', _shapeSettings.kind.name);
    await colour('shape_color', _shapeSettings.color);
    await prefs.setDouble('shape_opacity', _shapeSettings.opacity);
    await prefs.setBool('shape_filled', _shapeSettings.filled);
    await prefs.setDouble('shape_width', _shapeSettings.strokeWidth);
    await prefs.setStringList(
        'recent_colors', _recentColors.map((c) => c.toARGB32().toString()).toList());
  }

  void _addRecent(Color color) {
    _recentColors = [color, ..._recentColors.where((c) => c.toARGB32() != color.toARGB32())]
        .take(8)
        .toList();
  }

  /// Makes [style] the active tool, with its own colour/opacity/size.
  void _applyTool(BrushStyle style) {
    final base = BrushSettings.forStyle(style);
    final settings = _basic
        // Basic: everything in the one colour, at the one size
        ? switch (style) {
            BrushStyle.fill => base.copyWith(color: _basicColor, opacity: 1),
            BrushStyle.eraser => base.copyWith(size: _basicSize * 2.5),
            _ => base.copyWith(color: _basicColor, opacity: 1, size: _basicSize, nib: BrushNib.pen),
          }
        : switch (style) {
            BrushStyle.fill => base.copyWith(color: _fillColor, opacity: _fillOpacity),
            BrushStyle.eraser => base.copyWith(size: _eraserSize),
            _ => base.copyWith(color: _penColor, opacity: _penOpacity, size: _penSize, nib: _penNib),
          };
    setState(() => _brushSettings = settings);
    final canvas = _canvasKey.currentState;
    canvas?.brushSettings = settings;
    canvas?.textSettings = _textSettings;
    canvas?.shapeSettings = _basic ? _basicShapeSettings : _shapeSettings;
    canvas?.fillPhoto = _fillUsesPhoto && !_basic ? _fillPhotoImage : null;
    canvas?.smoothing = _advanced ? _penSmoothing : 0;
    canvas?.lassoColour = _penColor; // the lasso's Recolour
    canvas?.symmetry = _advanced ? _symmetry : SymmetryMode.off;
  }

  /// Tap a tool to choose it; tap the chosen tool again for its settings.
  void _onToolTap(BrushStyle style) {
    if (_basic) {
      // Basic tools have no panels of their own, but Shapes: tapped again,
      // the shapes to choose from
      // (Inner Beasties' stickers: the stickers to choose from at once)
      if (style == BrushStyle.shape && (_brushSettings.style == style || _kids)) {
        _openBasicShapes();
      } else {
        _applyTool(style);
      }
      return;
    }
    if (_brushSettings.style == style) {
      _openToolPanel(style);
    } else {
      _applyTool(style);
    }
  }

  /// Advanced: the panel's eyedropper was tapped. Waits for a tap on the
  /// drawing, then reopens the panel with the colour found there.
  Future<void> _afterPick(ValueNotifier<bool>? pick, BrushStyle style) async {
    if (pick == null || !pick.value || !mounted) return;
    final colour = await _canvasKey.currentState?.pickColour();
    if (colour == null || !mounted) return;
    await _openToolPanel(style, startColour: colour);
  }

  Future<void> _openToolPanel(BrushStyle style, {Color? startColour}) async {
    if (style == BrushStyle.text || style == BrushStyle.shape) {
      // a tool's panel always selects that tool (and leaves another tool's
      // selection), then edits the selected text or shape, if any
      if (_brushSettings.style != style) _applyTool(style);
      await _openItemPanel(style, startColour: startColour);
      return;
    }
    final pick = _advanced ? ValueNotifier(false) : null;
    if (style == BrushStyle.eraser) {
      final size = await showSizeSheet(context, title: 'Eraser size', value: _eraserSize);
      if (size != null) _eraserSize = size;
    } else {
      final fill = style == BrushStyle.fill;
      final usePhoto = ValueNotifier(_fillUsesPhoto && _fillPhotoBytes != null);
      Uint8List? photo = _fillPhotoBytes;
      final result = await showAdvancedColorPicker(
        context,
        // the pen's panel opens with its Pen / Pencil / Brush choice instead
        title: fill ? 'Fill' : null,
        currentColor: startColour ?? (fill ? _fillColor : _penColor),
        currentOpacity: fill ? _fillOpacity : _penOpacity,
        currentThickness: _penSize,
        showThickness: !fill,
        recentColors: _recentColors,
        currentNib: fill ? null : _penNib,
        pickRequest: pick,
        // the fill: its colour, or a photo; Advanced pen: smoothing, symmetry
        options: fill
            ? FillSourceOptions(
                usePhoto: usePhoto,
                photo: photo,
                pickPhoto: _pickPhoto,
                onPhoto: (b) => photo = b,
              )
            : _advanced
                ? PenOptions(
                    smoothing: _penSmoothing,
                    symmetry: _symmetry,
                    onChanged: (sm, sy) {
                      _penSmoothing = sm;
                      _symmetry = sy;
                    },
                  )
                : null,
        colourHidden: fill ? usePhoto : null,
      );
      if (fill) {
        if (photo != null && !identical(photo, _fillPhotoBytes)) {
          _fillPhotoBytes = photo;
          final codec = await ui.instantiateImageCodec(photo!);
          _fillPhotoImage = (await codec.getNextFrame()).image;
        }
        _fillUsesPhoto = usePhoto.value && _fillPhotoImage != null;
      }
      if (result == null) return;
      final (color, opacity, thickness, nib) = result;
      if (fill) {
        _fillColor = color;
        _fillOpacity = opacity;
      } else {
        _penColor = color;
        _penOpacity = opacity;
        _penSize = thickness;
        if (nib != null) _penNib = nib;
      }
      _addRecent(color);
    }
    if (!mounted) return;
    _applyTool(style); // the tool you adjusted stays selected
    _saveToolSettings();
    await _afterPick(pick, style);
  }

  /// The text or shape panel. With a text or shape selected it shows and
  /// changes that one; the choice also becomes the tool's setting.
  Future<void> _openItemPanel(BrushStyle style, {Color? startColour}) async {
    final canvas = _canvasKey.currentState;
    final selected = canvas?.selectedItem;
    final pick = _advanced ? ValueNotifier(false) : null;
    if (style == BrushStyle.text) {
      var t = selected is TextItem ? TextToolSettings.of(selected) : _textSettings;
      if (startColour != null) t = t.copyWith(color: startColour);
      final result = await showAdvancedColorPicker(
        context,
        title: 'Text',
        pickRequest: pick,
        currentColor: t.color,
        currentOpacity: t.opacity,
        showThickness: false,
        recentColors: _recentColors,
        options: TextOptions(initial: t, onChanged: (v) => t = v),
      );
      if (result == null || !mounted) return;
      final (color, opacity, _, _) = result;
      t = t.copyWith(color: color, opacity: opacity);
      _textSettings = t;
      _addRecent(color);
      if (selected is TextItem) canvas?.updateSelected((i) => t.applyTo(i as TextItem));
      canvas?.resumeEditing();
    } else {
      var sh = selected is ShapeItem ? ShapeToolSettings.of(selected) : _shapeSettings;
      if (startColour != null) sh = sh.copyWith(color: startColour);
      final usePhoto = ValueNotifier(sh.fillsWithPhoto);
      final colourHidden = ValueNotifier(false);
      Uint8List? photo = selected is ShapeItem ? null : _shapeSettings.photoBytes;
      final photoBefore = photo;
      final result = await showAdvancedColorPicker(
        context,
        title: 'Shape',
        pickRequest: pick,
        currentColor: sh.color,
        currentOpacity: sh.opacity,
        currentThickness: sh.strokeWidth,
        thicknessLabel: 'Line width',
        recentColors: _recentColors,
        options: ShapeOptions(
          initial: sh,
          onChanged: (v) => sh = v,
          usePhoto: usePhoto,
          photo: photo,
          pickPhoto: _pickPhoto,
          onPhoto: (b) => photo = b,
          colourHidden: colourHidden,
        ),
        colourHidden: colourHidden,
      );
      if (result == null || !mounted) return;
      final (color, opacity, width, _) = result;
      sh = sh.copyWith(color: color, opacity: opacity, strokeWidth: width);
      // filled with a photo: the chosen one (a new choice is decoded), or
      // the shape's own; otherwise none
      if (sh.filled && usePhoto.value) {
        if (photo != null && !identical(photo, photoBefore)) {
          final codec = await ui.instantiateImageCodec(photo!);
          sh = sh.withPhoto((await codec.getNextFrame()).image, photo);
        } else if (sh.photo == null && _shapeSettings.photo != null) {
          sh = sh.withPhoto(_shapeSettings.photo, _shapeSettings.photoBytes);
        }
      } else {
        sh = sh.withPhoto(null, null);
      }
      _shapeSettings = sh;
      _addRecent(color);
      if (selected is ShapeItem) canvas?.updateSelected((i) => sh.applyTo(i as ShapeItem));
    }
    _applyTool(style);
    _saveToolSettings();
    await _afterPick(pick, style);
  }

  /// A photo from the phone, made no bigger than needed for filling.
  Future<Uint8List?> _pickPhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      return file == null ? null : await file.readAsBytes();
    } catch (e) {
      debugPrint('Photo pick failed: $e');
      return null;
    }
  }

  /// None yet: records one; otherwise lists them (play, delete, add another).
  void _onRecordAudio() async {
    final result = await editVoiceNotes(context, _voiceNotes);
    if (result != null && mounted) {
      setState(() => _voiceNotes = result);
    }
  }

  void _onUndo() {
    _canvasKey.currentState?.undo();
    // Force rebuild to show updated canvas
    setState(() {});
  }

  void _onRedo() {
    _canvasKey.currentState?.redo();
    setState(() {});
  }

  bool get _canUndo => _canvasKey.currentState?.canUndo ?? false;
  bool get _canRedo => _canvasKey.currentState?.canRedo ?? false;

  void _onClear() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Clear Canvas?', style: TextStyle(color: _ink, fontWeight: FontWeight.bold)),
        content: Text('This will erase your current drawing.', style: TextStyle(color: AppTheme.inkText)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _canvasKey.currentState?.clear();
            },
            child: Text('Clear', style: TextStyle(color: _ink, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }


  /// Saving a drawing under its own name again: replace it?
  Future<bool> _confirmReplace(String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: _paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Replace "$title"?', style: TextStyle(color: _ink, fontWeight: FontWeight.bold)),
        content: Text(
            'This saves over your saved drawing. To keep both, save this one with a new name.',
            style: TextStyle(color: AppTheme.inkText)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Replace', style: TextStyle(color: _ink, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  /// Asks for a free drawing's title; null if cancelled.
  Future<String?> _askTitle() async {
    final ctl = TextEditingController(text: widget.meditationTitle);
    ctl.selection = TextSelection(baseOffset: 0, extentOffset: ctl.text.length); // type to replace
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: _paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Name your drawing', style: TextStyle(color: _ink, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 60,
          style: TextStyle(color: AppTheme.inkText),
          cursorColor: AppTheme.inkText,
          decoration: InputDecoration(
            hintText: 'My Drawing',
            counterText: '',
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppTheme.inkTextMuted)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppTheme.inkText, width: 1.5)),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(ctl.text),
            child: Text('Save', style: TextStyle(color: _ink, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (title == null) return null;
    final t = title.trim();
    return t.isEmpty ? 'My Drawing' : t;
  }

  /// Free drawings (named as they're saved), with AI enhance available:
  /// the AI enhance pill on the sheet.
  bool get _toolHasSheetButtons =>
      const {BrushStyle.select, BrushStyle.text, BrushStyle.shape}.contains(_brushSettings.style);

  /// AI enhance on the sheet: free drawings, and (Inner Lands, always) the
  /// drawings made in a meditation, where the kept image becomes that step's
  /// drawing, painted over from there.
  bool get _offersEnhance => AiEnhanceService.instance != null && (widget.asksTitle || Flavor.isInnerLands);

  // Saved on this screen already (AI enhance saves without leaving):
  // the entry it went to and its name; later saves go there silently.
  int? _savedAs;
  String? _savedTitle;
  bool _changedSinceSave = false;
  /// AI enhance was used here (not offered again on leaving).
  bool _enhanced = false;
  /// The first saved drawing (entry, 1-based index): every image kept here
  /// joins its AI entry as a version.
  (int, int)? _original;
  /// The image kept last round, now painted over: it's part of this
  /// drawing (saved with it, under its own name: user, no "(continued)"
  /// copies), and goes with it to the AI so the next one builds on it.
  Uint8List? _lastRound;

  /// The drawing as it was before it was first enhanced in this visit
  /// (kept as the original), and whether its enhanced version has been
  /// saved yet (later saves update it).
  Uint8List? _preEnhance;
  bool _versionSaved = false;

  /// Where the next save goes: (title, sessionTime, new name?), or null if
  /// the person cancelled. Asks for the name only the first time.
  Future<(String?, int)?> _saveTarget() async {
    if (_savedAs != null) return (_savedTitle, _savedAs!);
    if (!widget.asksTitle) return (null, widget.sessionTime);
    // a free drawing is named as it's saved
    _canvasKey.currentState?.finishEditing();
    final title = await _askTitle();
    if (title == null || !mounted) return null; // cancelled: keep drawing
    var sessionTime = widget.sessionTime;
    if (widget.savedBefore) {
      if (title == widget.meditationTitle) {
        // the same name: save over the saved one, once confirmed
        if (!await _confirmReplace(title) || !mounted) return null;
      } else {
        // a new name: a new drawing; the saved one stays as it was
        sessionTime = DateTime.now().millisecondsSinceEpoch;
      }
    }
    return (title, sessionTime);
  }

  /// The name shown at the top: the one it was saved under here, once named.
  String? get _shownName => _savedTitle ?? widget.drawingName;


  /// The drawing as it stands, with its link to the original drawing when
  /// it's painted over an AI image (so a later visit carries on the rounds).
  CanvasSnapshot? _snap() => _canvasKey.currentState?.snapshot()?.withEnhanceOf(_lastRound == null ? null : _original);


  /// Saves the drawing to the Journal; returns (png, sessionTime), or null.
  Future<(Uint8List, int)?> _saveDrawing() async {
    final target = await _saveTarget();
    if (target == null || !mounted) return null;
    final (title, sessionTime) = target;
    // named: now it's saving (not while the name is being asked)
    setState(() => _isSaving = true);
    final imageData = await _canvasKey.currentState?.export();
    if (imageData == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to save drawing')));
      }
      return null;
    }
    // Enhanced (here, or before and reopened): the original drawing keeps
    // its place (user: the pre-enhanced drawing is preserved), and the
    // picture as it is now goes in as its enhanced version, labelled
    // "... (Enhanced)", the last page of the entry.
    final enhancedBefore = widget.initialCanvas?.base != null;
    final original = _preEnhance;
    if (original != null || !enhancedBefore) {
      await _databaseService.saveDrawing(
        meditationId: widget.meditationId,
        meditationTitle: title ?? widget.meditationTitle,
        sessionTime: sessionTime,
        drawingIndex: widget.drawingIndex,
        drawingName: title ?? widget.drawingName,
        drawing: original ?? imageData,
        voiceNotes: _voiceNotes,
        updateTitle: title != null,
        // the sheet it's on (Inner Lands: dark in Space, paper in Paper)
        sheetColour: Flavor.isInnerLands ? AppTheme.sheet.toARGB32() : null,
      );
    }
    if (original != null || enhancedBefore) {
      final label = title ?? _savedTitle ?? widget.drawingName ?? widget.meditationTitle;
      await _databaseService.saveAiImage(
        title: title ?? _savedTitle ?? widget.meditationTitle,
        image: imageData,
        sourceSessionTime: sessionTime,
        sourceDrawingIndex: widget.drawingIndex,
        label: '$label (Enhanced)',
        // saved again: the same version, updated
        replaceLast: _versionSaved || enhancedBefore,
      );
      _versionSaved = true;
    }
    if (title != null) {
      _savedTitle = title;
      _savedAs = sessionTime;
    }
    _changedSinceSave = false;
    await _saveReplay(sessionTime);
    return (imageData, sessionTime);
  }

  /// Inner Lands: how the drawing was made (its rounds, each time it was
  /// enhanced, and the drawing now), for the replay in story videos. Never
  /// stops the drawing being saved.
  Future<void> _saveReplay(int sessionTime) async {
    if (!Flavor.isInnerLands) return;
    try {
      final canvas = _canvasKey.currentState;
      final now = canvas?.snapshot();
      if (canvas == null || now == null) return;
      await ReplayStore().save(sessionTime, widget.drawingIndex, [...canvas.rounds, now],
          carriesOn: widget.initialCanvas?.base != null);
    } catch (e) {
      debugPrint('replay not saved: $e');
    }
  }

  /// A save is under way (from the name prompt on): taps on save or AI
  /// enhance meanwhile do nothing.
  bool _busy = false;

  Future<void> _onSave() async {
    if (_busy) return;
    _busy = true;
    try {
      final saved = await _saveDrawing();
      if (saved == null) return;
      final (imageData, sessionTime) = saved;
      // prepare the version shown back in the meditation (no sheet colour,
      // cropped to the drawing) before leaving, so it can appear at once
      final display = await extractDrawing(imageData);
      if (mounted) {
        // with the strokes and fills, so the drawing can be reopened
        Navigator.of(context).pop(PaintResult(
          display: display,
          canvas: _snap(),
          voiceNotes: _voiceNotes,
          savedAs: sessionTime,
          enhanced: _enhanced,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving: $e')));
      }
    } finally {
      _busy = false;
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// AI enhance, without leaving: saves the drawing (named the first time,
  /// then quietly), opens Enhance on it and, if an image is kept, carries
  /// on with that image as the sheet to paint over. Round after round.
  Future<void> _onEnhance() async {
    if (_busy) return;
    if (_snap() == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Draw something first')));
      return;
    }
    // (user: no saving or naming first; the image kept comes back onto the
    // sheet, and is saved with the drawing, under its name, when it's saved)
    return _enhanceHere();
  }

  /// AI enhance from the sheet: the drawing as it is now (nothing saved:
  /// in a meditation, the meditation saves it when it ends; a free drawing,
  /// when it's saved), enhanced; the image kept is painted over from here,
  /// and is saved as (part of) this drawing, under its own name (in a
  /// meditation: this step's drawing, so it's in the review too).
  Future<void> _enhanceHere() async {
    _busy = true;
    Uint8List? png;
    try {
      png = await _canvasKey.currentState?.export();
    } finally {
      _busy = false;
    }
    if (png == null || !mounted) return;
    final i = math.max(0, widget.drawingIndex - 1);
    final drawings = List<Uint8List?>.filled(i + 1, null)..[i] = png;
    final labels = List<String?>.filled(i + 1, null)..[i] = widget.drawingName;
    final notes = List<List<Uint8List>>.generate(i + 1, (k) => k == i ? List.of(_voiceNotes) : const []);
    final session = SavedSession(
      meditationId: widget.meditationId,
      meditationTitle: widget.meditationTitle,
      sessionTime: widget.sessionTime,
      drawings: drawings,
      drawingLabels: labels,
      voiceNotes: notes,
    );
    final outcome = await openEnhanceFor(context, session, i, lastRound: _lastRound, keepsToJournal: false);
    // the first image kept: the drawing until now is the original
    if (outcome?.image != null && _lastRound == null && widget.initialCanvas?.base == null) _preEnhance ??= png;
    if (!mounted || outcome == null) return;
    _enhanced = true;
    // voice notes recorded there belong to this drawing
    if (outcome.notes.isNotEmpty) setState(() => _voiceNotes.addAll(outcome.notes));
    final image = outcome.image;
    if (image == null) return;
    _lastRound = image;
    _changedSinceSave = true;
    await _canvasKey.currentState?.paintOver(image);
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------- eyes closed

  /// Drawing with eyes closed: the sheet is dark, the marks hidden, the
  /// tools away; the finger is felt (light ticks) rather than seen.
  bool _eyesClosed = false;
  /// The dark cover is up (it fades away slowly when the eyes open).
  bool _covered = false;
  /// The opening words, shown for a few seconds.
  bool _prompting = false;
  Offset? _feltAt; // where the last tick was felt

  void _closeEyes() {
    _canvasKey.currentState?.deselect();
    // the pen (or eraser) as it is: taps for fill, text or shapes would be lost
    if (_brushSettings.style != BrushStyle.pen && _brushSettings.style != BrushStyle.eraser) {
      _applyTool(BrushStyle.pen);
    }
    setState(() {
      _eyesClosed = true;
      _covered = true;
      _prompting = true;
    });
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _prompting = false);
    });
  }

  void _openEyes() {
    setState(() {
      _covered = false; // the drawing fades in
      _prompting = false;
    });
    Future.delayed(_revealTime, () {
      if (mounted && !_covered) setState(() => _eyesClosed = false);
    });
  }

  static const _revealTime = Duration(seconds: 2);

  /// A light tick every little way the finger moves, so marks are felt.
  void _feel(Offset p, {bool down = false}) {
    if (down) {
      _feltAt = p;
      HapticFeedback.selectionClick();
      return;
    }
    final last = _feltAt;
    if (last == null || (p - last).distance >= 36) {
      _feltAt = p;
      HapticFeedback.selectionClick();
    }
  }

  /// Covers the sheet while eyes are closed: the marks are made, unseen.
  /// Touches go through to the canvas (and are felt on the way).
  Widget _eyesClosedCover() {
    final dark = AppTheme.isNeon ? const Color(0xFF04060B) : const Color(0xFF1C1915);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _feel(e.localPosition, down: true),
      onPointerMove: (e) => _feel(e.localPosition),
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _covered ? 1 : 0,
          duration: _covered ? const Duration(milliseconds: 400) : _revealTime,
          curve: Curves.easeInOut,
          child: ColoredBox(
            color: dark,
            child: Align(
              alignment: const Alignment(0, -0.6),
              child: AnimatedOpacity(
                opacity: _prompting ? 1 : 0,
                duration: const Duration(milliseconds: 1200),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    'Close your eyes and let your hand draw what you feel',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 18, height: 1.4),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The way back: one wide bar, easy to find on opening the eyes.
  Widget _openEyesBar() => Semantics(
        button: true,
        label: 'Open your eyes',
        child: Material(
          color: Colors.white.withValues(alpha: 0.12),
          shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _covered ? _openEyes : null,
            child: const SizedBox(
              height: 60,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 10,
                  children: [
                    Icon(Icons.visibility_outlined, color: Colors.white, size: 22),
                    Text('Open your eyes',
                        style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  /// The lasso's Recolour: which colour to repaint the selection in (your
  /// recent colours first, then the full grid).
  Future<Color?> _pickRecolour() {
    Widget swatch(BuildContext ctx, Color c) => Semantics(
          button: true,
          label: 'Recolour',
          child: GestureDetector(
            onTap: () => Navigator.pop(ctx, c),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.divider, width: 2),
              ),
            ),
          ),
        );
    return showModalBottomSheet<Color>(
      context: context,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Recolour to', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(color: AppTheme.inkText, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              if (_recentColors.isNotEmpty) ...[
                Wrap(spacing: 8, runSpacing: 8, children: [for (final c in _recentColors) swatch(ctx, c)]),
                const SizedBox(height: 14),
              ],
              Wrap(spacing: 8, runSpacing: 8, children: [for (final (c, _) in kBasicColours) swatch(ctx, c)]),
            ],
          ),
        ),
      ),
    );
  }

  /// The paper this drawing is on (the canvas keeps it).
  PaperGround get _ground => _canvasKey.currentState?.ground ?? widget.initialCanvas?.ground ?? PaperGround.plain;

  /// Standard: the paper's button in the top bar, its swatch as the icon.
  Widget _topPaperButton() => IconButton(
        key: const ValueKey('paper-top'),
        tooltip: 'Paper',
        visualDensity: VisualDensity.compact,
        onPressed: _choosePaper,
        icon: _PaperSwatch(ground: _ground, size: 22, sheet: AppTheme.sheet, ink: _ink),
      );

  /// The small round "Paper" button, beside Eyes closed.
  Widget _paperButton() => Tooltip(
        message: 'Paper',
        child: Material(
          color: _paper.withValues(alpha: 0.9),
          shape: CircleBorder(side: BorderSide(color: _ink.withValues(alpha: 0.25))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _choosePaper,
            child: SizedBox(
              width: 38,
              height: 38,
              child: Center(
                // the paper it's on, as a small swatch
                child: _PaperSwatch(ground: _ground, size: 20, sheet: AppTheme.sheet, ink: _ink),
              ),
            ),
          ),
        ),
      );

  Future<void> _choosePaper() async {
    await PaperGround.ensureTiles();
    if (!mounted) return;
    // chosen as you tap (texture and colour separately); the sheet follows
    void apply(PaperGround g) {
      _canvasKey.currentState?.ground = g;
      setState(() {});
    }

    Widget option(BuildContext ctx, StateSetter redraw, PaperGround look, bool selected, String label, Key key,
            PaperGround Function() choose, double width, double size) =>
        Semantics(
          button: true,
          selected: selected,
          label: label,
          child: GestureDetector(
            key: key,
            onTap: () {
              apply(choose());
              redraw(() {});
            },
            child: SizedBox(
              width: width,
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: selected ? AppTheme.primary : AppTheme.divider, width: selected ? 3 : 1),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _PaperSwatch(ground: look, size: size, sheet: AppTheme.sheet, ink: AppTheme.inkText),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: TextStyle(color: AppTheme.inkText, fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        );

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, redraw) {
        final g = _ground;
        final heading = Theme.of(ctx).textTheme.titleSmall?.copyWith(color: AppTheme.inkText, fontWeight: FontWeight.w600);
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Paper',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(color: AppTheme.inkText, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 14),
                  Text('Texture', style: heading),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final t in PaperTexture.values)
                        option(ctx, redraw, g.withTexture(t), t == g.texture, t.displayName, ValueKey('paper-${t.name}'),
                            () => _ground.withTexture(t), 76, 64),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text('Colour', style: heading),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      option(ctx, redraw, g.withTone(null), g.tone == null, 'Natural', const ValueKey('paper-tone-natural'),
                          () => _ground.withTone(null), 64, 52),
                      for (final c in PaperTone.values)
                        option(ctx, redraw, g.withTone(c), c == g.tone, c.displayName, ValueKey('paper-tone-${c.name}'),
                            () => _ground.withTone(c), 64, 52),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  /// The small "Eyes closed" button on the sheet, beside AI enhance.
  Widget _eyesClosedButton() => Material(
        color: _paper.withValues(alpha: 0.9),
        shape: StadiumBorder(side: BorderSide(color: _ink.withValues(alpha: 0.25))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _closeEyes,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Icon(Icons.visibility_off_outlined, size: 18, color: _ink),
                Text('Eyes closed', style: TextStyle(color: _ink, fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      );

  /// The AI enhance pill, on the sheet: the app's main draw, so a word, not
  /// an icon, in the accent colour.
  Widget _enhancePill() => Material(
        color: AppTheme.accent,
        shape: const StadiumBorder(),
        elevation: 2,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: _isSaving ? null : _onEnhance,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: _isSaving
                ? const SizedBox(width: 72, height: 18, child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))))
                // (user: the sparkle, to the left of the words)
                : const Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                    Icon(Icons.auto_awesome, size: 16, color: Colors.white),
                    Text('AI enhance',
                        style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.2)),
                  ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final pad = MediaQuery.of(context).padding;
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    // a free drawing isn't lost by closing it, by any route: it's kept as a draft
    return PopScope(
      // Inner Beasties: only its ✕ closes it (user): a stroke from the edge of
      // the screen is Android's Back, and lost the drawing
      canPop: !widget.keepsDraft && !_kids,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_kids) _close();
      },
      // the overflow open: a tap elsewhere (toolbar, top bar) also closes it
      child: Listener(
      onPointerDown: (e) {
        if (!_menuOpen) return;
        final box = _menuKey.currentContext?.findRenderObject() as RenderBox?;
        final hit = box != null && (box.localToGlobal(Offset.zero) & box.size).contains(e.position);
        if (!hit) _closeMenu();
      },
      child: DecoratedBox(
      // (Inner Beasties: its warm paper shows through)
      decoration: BoxDecoration(color: _kids ? Colors.transparent : _chrome),
      child: Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: false,
      // the keyboard (typing text) covers the tools rather than squeezing
      // the canvas, which would refit and move the drawing
      resizeToAvoidBottomInset: false,
      appBar: landscape ? null : AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _ink,
        systemOverlayStyle:
            _kids ? SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent) : AppTheme.statusBarStyle,
        iconTheme: IconThemeData(color: _ink),
        toolbarHeight: _kids ? 62 : null,
        leadingWidth: _kids ? 64 : null,
        // eyes closed: nothing up here to touch by accident
        leading: _eyesClosed
            ? const SizedBox.shrink()
            : _kids
                ? Center(child: PuffyButton.icon(Icons.close_rounded, label: 'Close', onTap: _close))
                : IconButton(
                icon: Icon(Icons.close),
                tooltip: 'Close',
                onPressed: _close,
              ),
        // (Inner Beasties: only the buttons; its name was always cut short)
        title: _eyesClosed || _kids
            ? null
            : Text(
                _shownName ?? 'Your Expression',
                style: TextStyle(fontSize: 16, color: _ink, fontWeight: FontWeight.w600),
              ),
        actions: _eyesClosed ? const [] : _kids ? [
          for (final b in [
            PuffyButton.icon(_voiceNotes.isNotEmpty ? Icons.mic_rounded : Icons.mic_none_rounded,
                label: 'Voice notes', onTap: _onRecordAudio, ink: _voiceNotes.isNotEmpty ? _kidsGo : _ink),
            PuffyButton.icon(Icons.undo_rounded, label: 'Undo', onTap: _canUndo ? _onUndo : null),
            PuffyButton.icon(Icons.redo_rounded, label: 'Redo', onTap: _canRedo ? _onRedo : null),
            PuffyButton.icon(Icons.delete_outline_rounded, label: 'Clear', onTap: _onClear),
            PuffyButton.icon(Icons.check_rounded,
                label: 'Save', onTap: _isSaving ? null : _onSave, colour: const Color(0xFF4CCB7F), ink: Colors.white, size: 48),
          ])
            Padding(padding: const EdgeInsets.only(right: 9), child: Center(child: b)),
        ] : [
          // Standard: the paper in the top bar (no Eyes closed: user)
          if (_standard) _topPaperButton(),
          _voiceNoteButton(),
          // compact, so six buttons and the title fit on small phones
          IconButton(
              icon: const Icon(Icons.undo),
              onPressed: _canUndo ? _onUndo : null,
              tooltip: 'Undo',
              visualDensity: VisualDensity.compact),
          IconButton(
              icon: const Icon(Icons.redo),
              onPressed: _canRedo ? _onRedo : null,
              tooltip: 'Redo',
              visualDensity: VisualDensity.compact),
          IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: _onClear,
              tooltip: 'Clear',
              visualDensity: VisualDensity.compact),
          Padding(
            padding: const EdgeInsets.only(left: 2, right: 10),
            child: _saveButton(),
          ),
        ],
      ),
      body: Stack(
        children: [
          // the drawing sheet, lying on the textured paper; while text is
          // typed behind the keyboard, it slides up until the text is clear
          // of it, and back down after
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
            tween: Tween(end: _sheetLift(context)),
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            builder: (context, lift, child) {
              _lifted = lift;
              return Transform.translate(offset: Offset(0, -lift), child: child);
            },
            child: Padding(
              // landscape: tools down the right-hand side, so the sheet
              // keeps the full height
              padding: landscape
                  ? EdgeInsets.fromLTRB(10 + 76 + pad.left, 10, 10 + 64 + pad.right, 10 + bottomInset)
                  : EdgeInsets.fromLTRB(14, 4, 14, bottomInset + 96),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_kids ? 26 : 10),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF3B3326).withValues(alpha: 0.16),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_kids ? 24 : 8),
                  child: Stack(
                    children: [
                      // the sheet: handmade paper (not part of the saved drawing)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppTheme.sheet,
                            image: AppTheme.paperTextureFor(context),
                          ),
                        ),
                      ),
                      // optionally, the part of the body being drawn on
                      if (widget.underlay != null)
                        Positioned.fill(child: IgnorePointer(child: widget.underlay!)),
                      // the transparent drawing canvas on top
                      Positioned.fill(
                        child: PaintCanvas(
                          key: _canvasKey,
                          initial: widget.initialCanvas,
                          onTextStyle: () => _openToolPanel(BrushStyle.text),
                          onPickRecolour: _pickRecolour, // the lasso's Recolour
                          allowRotation: _advanced, // two fingers also turn the paper
                          allowSkew: _advanced, // slant handles on shapes
                          itemActions: !_basic, // Basic: no menu above a shape (user)
                          placeOnTap: _kids, // stickers: tap to put one down
                          // undo / redo buttons follow what can be undone
                          onHistoryChanged: () {
                            _changedSinceSave = true;
                            if (mounted) setState(() {});
                          },
                        ),
                      ),
                      if (widget.corner != null) Positioned.fill(child: SwipeAwayCorner(child: widget.corner!)),
                      // eyes closed: the marks are made, unseen
                      if (_eyesClosed) Positioned.fill(child: _eyesClosedCover()),
                      // AI enhance, Eyes closed and Paper, in a row at the top
                      // left of the sheet; in landscape below the name. AI
                      // enhance is always there (user); the other two not with
                      // Select, Text or Shape (their own buttons appear on the
                      // sheet, and mustn't be hidden behind these)
                      if (_canvasKey.currentState?.cropping ?? false)
                        Positioned(top: 8, left: 8, right: 8, child: _cropBar()),
                      if (!_eyesClosed && !(_canvasKey.currentState?.cropping ?? false))
                        Positioned(
                          top: landscape && _shownName != null ? 34 : 8,
                          left: 8,
                          // clear of the Advanced corner buttons; wraps if narrow
                          right: _advanced ? 64 : 8,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (_offersEnhance) _enhancePill(),
                              // (Advanced: these two are in the corner menu)
                              // (Standard: no Eyes closed, the paper in the top bar)
                              // (Inner Beasties: no Eyes closed, user)
                              if (!_advanced && !_standard && !_toolHasSheetButtons && !Flavor.isKids) _eyesClosedButton(),
                              if (!_advanced && !_standard && !_toolHasSheetButtons) _paperButton(),
                            ],
                          ),
                        ),
                      // the overflow open: a tap anywhere else on the sheet just
                      // closes it (no stray mark)
                      if (_menuOpen)
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _closeMenu,
                            onPanStart: (_) => _closeMenu(),
                          ),
                        ),
                      // Advanced: the lasso and the layers, at the canvas's corner
                      if (_advanced && !_eyesClosed && !(_canvasKey.currentState?.cropping ?? false))
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            spacing: 8,
                            children: [
                              _overflowMenu(),
                              if (_canvasKey.currentState?.maskMode ?? false)
                                // tap to stop editing the mask
                                GestureDetector(
                                  onTap: () => setState(() => _canvasKey.currentState?.maskMode = false),
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE53935),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('Editing mask',
                                            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                                        SizedBox(width: 4),
                                        Icon(Icons.close, color: Colors.white, size: 14),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            ),
          ),
          // landscape: close / undo / clear / save down the right side, and the
          // body area's name as a small label on the sheet (not saved)
          if (landscape && !_eyesClosed)
            Positioned(
              right: 8 + pad.right,
              top: 10,
              bottom: 10 + bottomInset,
              child: Center(child: _buildActionRail()),
            ),
          if (landscape && _shownName != null && !_eyesClosed)
            Positioned(
              left: 10 + 76 + pad.left + 12,
              top: 18,
              child: IgnorePointer(
                child: Text(
                  _shownName!,
                  style: TextStyle(fontSize: 13, color: _ink.withValues(alpha: 0.6), fontWeight: FontWeight.w600),
                ),
              ),
            ),
          // eyes closed: no tools, just the way back, along the bottom
          if (_eyesClosed)
            Positioned(
              left: landscape ? 10 + 76 + pad.left : 16,
              right: landscape ? 10 + 64 + pad.right : 16,
              bottom: bottomInset + (landscape ? 18 : 16),
              child: _openEyesBar(),
            )
          // toolbar: at the bottom, or down the left side in landscape
          else if (landscape)
            Positioned(
              left: 10 + pad.left,
              top: 4,
              bottom: 10 + bottomInset,
              child: Center(child: _buildSideToolbar()),
            )
          else
            Positioned(
              left: 16,
              right: 16,
              bottom: bottomInset + 16,
              child: _buildFloatingToolbar(),
            ),
        ],
      ),
      ),
    ),
    ),
    );
  }

  /// Leaves the drawing screen. A free drawing is handed back as a draft
  /// (with a preview for the Draw tab), so nothing is lost.
  Future<void> _close() async {
    if (_savedAs != null && !_changedSinceSave) {
      // saved here (AI enhance) and not changed since: done, not a draft
      Navigator.of(context).pop(PaintResult(savedAs: _savedAs, voiceNotes: _voiceNotes, enhanced: _enhanced));
      return;
    }
    if (!widget.keepsDraft) {
      Navigator.of(context).pop();
      return;
    }
    final canvas = _canvasKey.currentState;
    final snap = _snap();
    Uint8List? preview;
    if (snap != null) {
      final png = await canvas!.export();
      if (png != null) preview = await extractDrawing(png);
    }
    if (mounted) {
      Navigator.of(context).pop(PaintResult(saved: false, canvas: snap, voiceNotes: _voiceNotes, display: preview));
    }
  }

  Widget _buildFloatingToolbar() {
    if (_kids) return Puffy(colour: Colors.white, radius: 30, child: _buildMainToolbarRow());
    return Builder(
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            color: _paper,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF3B3326).withValues(alpha: 0.16),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Main toolbar row
              _buildMainToolbarRow(),
            ],
          ),
        );
      },
    );
  }

  /// Landscape: close, undo, clear and save in a column on the right
  /// (instead of the top bar).
  Widget _buildActionRail() {
    Widget action(IconData icon, String tip, VoidCallback? onTap) => IconButton(
          tooltip: tip,
          // dimmed when there's nothing to do (e.g. nothing to redo)
          icon: Icon(icon, color: onTap == null ? _ink.withValues(alpha: 0.3) : _ink),
          onPressed: onTap,
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            action(Icons.close, 'Close', _close),
            if (_standard) _topPaperButton(),
            _voiceNoteButton(),
            action(Icons.undo, 'Undo', _canUndo ? _onUndo : null),
            action(Icons.redo, 'Redo', _canRedo ? _onRedo : null),
            action(Icons.delete_outline, 'Clear', _onClear),
            const SizedBox(height: 6),
            _saveButton(),
          ],
        ),
      ),
    );
  }

  /// A small round button at the canvas's corner (Advanced).
  Widget _cornerButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool selected = false,
    Widget Function(Color colour)? glyph,
  }) =>
      Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? _selFill : _paper,
          shape: CircleBorder(side: BorderSide(color: _ink.withValues(alpha: selected ? 0 : 0.2))),
          elevation: 2,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: glyph?.call(selected ? Colors.white : _ink) ??
                    Icon(icon, size: 20, color: selected ? Colors.white : _ink),
              ),
            ),
          ),
        ),
      );

  /// Advanced: the layers, top first. Tap one to draw on it; each can be
  /// hidden, moved, faded, masked, renamed or deleted.
  Future<void> _openLayers() async {
    final canvas = _canvasKey.currentState;
    if (canvas == null) return;
    // layer and mask pictures, made once and remade after each change
    final thumbs = <String, Future<ui.Image?>>{};
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      constraints: panelConstraints(context),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          void act(VoidCallback f) {
            f();
            thumbs.clear();
            setSheet(() {});
          }

          Future<void> rename(CanvasLayer l) async {
            final ctl = TextEditingController(text: l.name);
            final name = await showDialog<String>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: _paper,
                title: Text('Rename layer', style: TextStyle(color: _ink)),
                content: TextField(controller: ctl, autofocus: true, style: TextStyle(color: AppTheme.inkText)),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                  TextButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('Rename')),
                ],
              ),
            );
            if (name != null && name.isNotEmpty) act(() => canvas.updateLayer(l.id, name: name));
          }

          Future<void> delete(CanvasLayer l) async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: _paper,
                title: Text('Delete "${l.name}"?', style: TextStyle(color: _ink)),
                content: Text('Everything on it will be removed.', style: TextStyle(color: AppTheme.inkText)),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                ],
              ),
            );
            if (ok == true) act(() => canvas.deleteLayer(l.id));
          }

          final layers = canvas.layers.reversed.toList(); // top first
          return SafeArea(
            child: Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
              decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(20)),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('Layers',
                              style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.w600, fontSize: 16)),
                        ),
                        TextButton.icon(
                          onPressed: () => act(canvas.addLayer),
                          icon: Icon(Icons.add, color: AppTheme.inkText),
                          label: Text('New layer', style: TextStyle(color: AppTheme.inkText)),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text('Done', style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    for (final l in layers) _layerRow(context, canvas, l, layers, act, rename, delete, thumbs),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (mounted) setState(() {}); // e.g. the mask label
  }

  /// One layer in the Layers panel: visibility, its picture and (if it has
  /// one) its mask's picture, its name, and moving it up or down. Tap the
  /// picture or name to draw on the layer, the mask picture to edit the
  /// mask; what you're working on is outlined. The current layer also
  /// shows its opacity and what can be done with it.
  Widget _layerRow(
    BuildContext context,
    PaintCanvasState canvas,
    CanvasLayer l,
    List<CanvasLayer> layers,
    void Function(VoidCallback) act,
    Future<void> Function(CanvasLayer) rename,
    Future<void> Function(CanvasLayer) delete,
    Map<String, Future<ui.Image?>> thumbs,
  ) {
    final active = l.id == canvas.activeLayer;
    final masked = canvas.hasMask(l.id);
    final editingMask = active && canvas.maskMode;
    void drawOn() => act(() {
          canvas.setActiveLayer(l.id);
        });
    void editMask() => act(() {
          if (!active) canvas.setActiveLayer(l.id);
          canvas.maskMode = true;
        });
    Widget picture({required bool mask, required bool outlined, required VoidCallback onTap, required String label}) {
      const size = Size(40, 52);
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final future = thumbs.putIfAbsent(
          '${l.id}-$mask', () => canvas.layerThumbnail(l.id, size * dpr, mask: mask));
      return Semantics(
        button: true,
        selected: outlined,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: size.width,
            height: size.height,
            margin: const EdgeInsets.only(right: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: outlined ? AppTheme.primary : AppTheme.divider,
                width: outlined ? 2.5 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: FutureBuilder<ui.Image?>(
              future: future,
              builder: (context, snap) => snap.data == null
                  ? const SizedBox.shrink()
                  : RawImage(image: snap.data, fit: BoxFit.contain),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 6, right: 8),
      decoration: BoxDecoration(
        color: active ? AppTheme.primary.withValues(alpha: 0.08) : null,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: active ? AppTheme.primary : AppTheme.divider),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  IconButton(
                    tooltip: l.visible ? 'Hide ${l.name}' : 'Show ${l.name}',
                    icon: Icon(l.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: l.visible ? AppTheme.inkText : AppTheme.inkTextMuted),
                    onPressed: () => act(() => canvas.updateLayer(l.id, visible: !l.visible)),
                  ),
                  picture(mask: false, outlined: active && !editingMask, onTap: drawOn, label: '${l.name}: draw on it'),
                  if (masked)
                    picture(mask: true, outlined: editingMask, onTap: editMask, label: '${l.name} mask: edit it'),
                  Expanded(
                    child: InkWell(
                      onTap: drawOn,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: AppTheme.inkText, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                            if (masked || editingMask)
                              Text(editingMask ? 'Editing its mask' : 'Has a mask',
                                  style: TextStyle(
                                      color: editingMask ? const Color(0xFFE53935) : AppTheme.inkTextSoft,
                                      fontSize: 11)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Move ${l.name} up',
                    icon: Icon(Icons.arrow_upward, color: AppTheme.inkTextSoft, size: 20),
                    onPressed: l == layers.first ? null : () => act(() => canvas.moveLayer(l.id, 1)),
                  ),
                  IconButton(
                    tooltip: 'Move ${l.name} down',
                    icon: Icon(Icons.arrow_downward, color: AppTheme.inkTextSoft, size: 20),
                    onPressed: l == layers.last ? null : () => act(() => canvas.moveLayer(l.id, -1)),
                  ),
                ],
              ),
            ),
            if (active)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 8, 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text('Opacity', style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                        Expanded(
                          child: Slider(
                            value: l.opacity,
                            activeColor: AppTheme.primary,
                            onChanged: (v) => act(() => canvas.updateLayer(l.id, opacity: v)),
                          ),
                        ),
                        Text('${(l.opacity * 100).round()}%',
                            style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                      ],
                    ),
                    // how the layer combines with what's beneath it
                    Row(
                      children: [
                        Text('Blend', style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              spacing: 6,
                              children: [
                                for (final b in LayerBlend.values)
                                  ChoiceChip(
                                    label: Text(b.displayName, style: const TextStyle(fontSize: 12)),
                                    selected: l.blend == b,
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (_) => act(() => canvas.updateLayer(l.id, blend: b)),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        // a mask hides parts of the layer without erasing them
                        if (!masked && !editingMask)
                          TextButton.icon(
                            onPressed: editMask,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add mask'),
                          ),
                        if (masked || editingMask)
                          TextButton(
                            onPressed: editingMask ? () => act(() => canvas.maskMode = false) : editMask,
                            child: Text(editingMask ? 'Stop editing mask' : 'Edit mask'),
                          ),
                        if (masked)
                          TextButton(
                            onPressed: () => act(() => canvas.deleteMask(l.id)),
                            child: const Text('Delete mask'),
                          ),
                        TextButton(onPressed: () => rename(l), child: const Text('Rename')),
                        if (layers.length > 1) TextButton(onPressed: () => delete(l), child: const Text('Delete')),
                      ],
                    ),
                    if (editingMask)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('Anything you draw, fill, write or add as a shape hides that part of this layer. The eraser brings it back.',
                            style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Voice notes (top bar): a crimson dot shows one note, a number more.
  Widget _voiceNoteButton() => IconButton(
        tooltip: 'Voice notes',
        visualDensity: VisualDensity.compact,
        onPressed: _onRecordAudio,
        icon: Badge(
          isLabelVisible: _voiceNotes.isNotEmpty,
          smallSize: 8,
          label: _voiceNotes.length > 1 ? Text('${_voiceNotes.length}') : null,
          backgroundColor: AppTheme.accent,
          child: Icon(_voiceNotes.isNotEmpty ? Icons.mic : Icons.mic_none, color: _ink),
        ),
      );

  /// Save: a round tick button.
  Widget _saveButton() => Material(
        color: _selFill,
        shape: AppTheme.isNeon ? CircleBorder(side: BorderSide(color: _selBorder)) : const CircleBorder(),
        child: IconButton(
          tooltip: 'Save',
          onPressed: _isSaving ? null : _onSave,
          icon: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.check, color: Colors.white),
        ),
      );

  /// Landscape: the tools in a column on the left.
  Widget _buildSideToolbar() {
    return Container(
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3B3326).withValues(alpha: 0.16),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SingleChildScrollView(child: _buildMainToolbarRow(vertical: true)),
    );
  }

  /// Basic: the colour and size, from the grid sheet.
  Future<void> _openBasicColours() async {
    final result = await showBasicColourSheet(context, colour: _basicColor, size: _basicSize);
    if (result == null || !mounted) return;
    _basicColor = result.$1;
    _basicSize = result.$2;
    _applyTool(_brushSettings.style == BrushStyle.eraser ? BrushStyle.pen : _brushSettings.style);
    _recolourBasicShape();
    _saveToolSettings();
  }

  /// Basic: the selected shape takes the colour, size and fill now chosen.
  void _recolourBasicShape() {
    final canvas = _canvasKey.currentState;
    if (canvas?.selectedItem is! ShapeItem) return;
    final sh = _basicShapeSettings;
    canvas!.updateSelected((i) => (i as ShapeItem).copyWith(color: sh.color, opacity: 1, filled: sh.filled, strokeWidth: sh.strokeWidth));
  }

  /// Basic: the shapes, big, and outline or filled.
  Future<void> _openBasicShapes() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _kids ? const Color(0xFFF5F9FD) : AppTheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, redraw) {
        Widget choice(String label, Key key, bool selected, Widget art, VoidCallback onTap) => Semantics(
              button: true,
              selected: selected,
              label: label,
              excludeSemantics: true,
              child: GestureDetector(
                key: key,
                onTap: () {
                  onTap();
                  redraw(() {});
                },
                child: _kids
                    ? Puffy(
                        colour: selected ? _kidsGo : Colors.white,
                        radius: 20,
                        depth: 6,
                        child: SizedBox(width: 64, height: 60, child: Padding(padding: const EdgeInsets.all(13), child: art)))
                    : AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: selected ? _selFill : _paper,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _ink.withValues(alpha: selected ? 0 : 0.15)),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: art,
                ),
              ),
            );
        Widget shapeArt(ShapeKind k, bool filled, Color c) =>
            CustomPaint(painter: ShapePreviewPainter(k, c, filled: filled), size: const Size.square(36));
        final heading = Theme.of(ctx).textTheme.titleMedium?.copyWith(color: AppTheme.inkText, fontWeight: FontWeight.w600);
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_kids)
                    // Inner Beasties: stickers, in groups; choosing one closes the
                    // panel, and a tap on the paper puts it down (user)
                    for (final (title, kinds) in stickerGroups) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 10),
                        child: Text(title, style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.w700, color: _ink)),
                      ),
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        for (final k in kinds)
                          choice(k.displayName, ValueKey('basic-shape-${k.name}'), k == _basicShape,
                              shapeArt(k, false, k == _basicShape ? Colors.white : _ink), () {
                            _basicShape = k;
                            _basicShapeFilled = false;
                            _applyTool(BrushStyle.shape);
                            Navigator.of(ctx).pop();
                          }),
                      ]),
                      const SizedBox(height: 8),
                    ]
                  else ...[
                  Text('Shapes', style: heading),
                  const SizedBox(height: 14),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final k in ShapeKind.values.where((k) => !k.isSticker))
                      choice(k.displayName, ValueKey('basic-shape-${k.name}'), k == _basicShape,
                          shapeArt(k, _basicShapeFilled && k != ShapeKind.line && k != ShapeKind.arrow,
                              k == _basicShape ? Colors.white : _ink), () {
                        _basicShape = k;
                        _applyTool(BrushStyle.shape);
                      }),
                  ]),
                  const SizedBox(height: 18),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final filled in [false, true])
                      choice(filled ? 'Filled' : 'Outline', ValueKey('basic-shape-${filled ? 'filled' : 'outline'}'),
                          filled == _basicShapeFilled, shapeArt(ShapeKind.circle, filled, filled == _basicShapeFilled ? Colors.white : _ink), () {
                        _basicShapeFilled = filled;
                        _applyTool(BrushStyle.shape);
                        _recolourBasicShape();
                      }),
                  ]),
                  ],
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  /// Basic: Draw, Fill and Eraser, and the colour, each labelled.
  Widget _buildBasicToolbarRow({required bool vertical}) {
    // in a row, each narrows a little if the five don't fit (small phones)
    Widget tool(String label, Widget icon, bool selected, VoidCallback onTap) =>
        vertical ? _basicTool(label, icon, selected, onTap) : Flexible(child: _basicTool(label, icon, selected, onTap));
    return _basicToolbar(vertical, tool);
  }

  Widget _basicTool(String label, Widget icon, bool selected, VoidCallback onTap) => Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              width: 64,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_kids)
                    Puffy(
                      colour: selected ? _kidsGo : const Color(0xFFEDF3F9),
                      radius: 24,
                      depth: 5,
                      press: selected ? 0 : 0.35,
                      child: SizedBox(width: 48, height: 48, child: Center(child: icon)),
                    )
                  else
                  _Lifted(
                    active: selected,
                    radius: 24,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: selected ? _selFill : _paper,
                        shape: BoxShape.circle,
                        border: Border.all(color: _ink.withValues(alpha: selected ? 0 : 0.15)),
                      ),
                      child: Center(child: icon),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: TextStyle(
                          fontSize: 12,
                          color: _ink,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
                ],
              ),
            ),
          ),
        );
  Widget _basicToolbar(bool vertical, Widget Function(String, Widget, bool, VoidCallback) tool) {
    final style = _brushSettings.style;
    Color on(bool sel) => sel ? Colors.white : _ink;
    final draw = style == BrushStyle.pen, fill = style == BrushStyle.fill, erase = style == BrushStyle.eraser;
    final shapes = style == BrushStyle.shape;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Flex(
        direction: vertical ? Axis.vertical : Axis.horizontal,
        mainAxisSize: vertical ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        spacing: vertical ? 8 : 0,
        children: [
          tool('Draw', Icon(Icons.draw, color: on(draw)), draw, () => _onToolTap(BrushStyle.pen)),
          tool('Fill', Icon(Icons.format_color_fill, color: on(fill)), fill, () => _onToolTap(BrushStyle.fill)),
          tool(
              _kids ? 'Stickers' : 'Shapes',
              KeyedSubtree(
                key: const ValueKey('basic-shapes'),
                child: CustomPaint(
                  painter: ShapePreviewPainter(_basicShape, on(shapes), filled: _basicShapeFilled),
                  size: const Size.square(24),
                ),
              ),
              shapes,
              () => _onToolTap(BrushStyle.shape),
            ),
          tool('Eraser', _EraserGlyph(color: on(erase)), erase, () => _onToolTap(BrushStyle.eraser)),
          // the colour (and size), shown as a dot of that size and colour
          tool(
            'Colour',
            _kids
                ? SizedBox(width: 32, height: 34, child: Puffy(colour: _basicColor, radius: 16, depth: 3))
                : Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: _basicColor,
                shape: BoxShape.circle,
                border: Border.all(color: _ink.withValues(alpha: 0.3)),
              ),
            ),
            false,
            _openBasicColours,
          ),
        ],
      ),
    );
  }

  Widget _buildMainToolbarRow({bool vertical = false}) {
    if (_basic) return _buildBasicToolbarRow(vertical: vertical);
    return Container(
      padding: vertical
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 8)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Flex(
        direction: vertical ? Axis.vertical : Axis.horizontal,
        mainAxisSize: vertical ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        spacing: vertical ? 6 : 0,
        children: [
          // Pen, fill, text and shape: each a pill with its colour as a
          // crescent. Tap the tool to choose it, tap it again (or the
          // crescent) for its own panel.
          _SplitToolButton(
            icon: _penNib.icon, // shows the chosen nib
            label: _penNib.displayName,
            // smudging lays no colour of its own: a plain, neutral pill
            swatch: _penNib == BrushNib.smudge ? _ink.withValues(alpha: 0.22) : _penColor.withValues(alpha: _penOpacity),
            vertical: vertical,
            isSelected: _brushSettings.style == BrushStyle.pen,
            onTool: () => _onToolTap(BrushStyle.pen),
            onSwatch: () => _openToolPanel(BrushStyle.pen),
          ),
          _SplitToolButton(
            icon: Icons.format_color_fill,
            label: 'Fill',
            swatch: _fillColor.withValues(alpha: _fillOpacity),
            // filling with a photo: the pill shows it
            swatchImage: _fillUsesPhoto ? _fillPhotoBytes : null,
            swatchOpacity: _fillOpacity,
            vertical: vertical,
            isSelected: _brushSettings.style == BrushStyle.fill,
            onTool: () => _onToolTap(BrushStyle.fill),
            onSwatch: () => _openToolPanel(BrushStyle.fill),
          ),
          _SplitToolButton(
            icon: Icons.title,
            label: 'Text',
            swatch: _textSettings.color.withValues(alpha: _textSettings.opacity),
            vertical: vertical,
            isSelected: _brushSettings.style == BrushStyle.text,
            onTool: () => _onToolTap(BrushStyle.text),
            onSwatch: () => _openToolPanel(BrushStyle.text),
          ),
          _SplitToolButton(
            icon: Icons.category_outlined,
            // shows the chosen shape
            glyph: CustomPaint(
              size: const Size(20, 20),
              painter: ShapePreviewPainter(
                _shapeSettings.kind,
                _brushSettings.style == BrushStyle.shape ? Colors.white : _ink,
              ),
            ),
            label: 'Shape',
            swatch: _shapeSettings.color.withValues(alpha: _shapeSettings.opacity),
            swatchImage: _shapeSettings.fillsWithPhoto ? _shapeSettings.photoBytes : null,
            swatchOpacity: _shapeSettings.opacity,
            vertical: vertical,
            isSelected: _brushSettings.style == BrushStyle.shape,
            onTool: () => _onToolTap(BrushStyle.shape),
            onSwatch: () => _openToolPanel(BrushStyle.shape),
          ),
          _ToolButton(
            icon: Icons.auto_fix_normal,
            tooltip: 'Eraser (tap again for size)',
            glyph: _EraserGlyph(
              color: _brushSettings.style == BrushStyle.eraser ? Colors.white : _ink,
            ),
            isSelected: _brushSettings.style == BrushStyle.eraser,
            onTap: () => _onToolTap(BrushStyle.eraser),
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final bool isSelected;
  final Color? isSelectedColor;
  final VoidCallback onTap;
  final Widget? glyph;
  final bool badge;
  /// The colour this tool paints in, shown as a bar under the icon.
  final Color? colorBar;
  final String? tooltip;

  const _ToolButton({
    required this.icon,
    this.glyph,
    this.badge = false,
    this.colorBar,
    this.tooltip,
    this.color,
    this.isSelected = false,
    this.isSelectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isColorButton = color != null;

    final button = GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isColorButton
              ? color
              : (isSelected ? (isSelectedColor ?? _selFill) : Colors.transparent),
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected
                ? _selBorder
                : (AppTheme.isNeon ? Colors.white.withValues(alpha: 0.10) : Colors.black.withValues(alpha: 0.15)),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isColorButton ? [
            BoxShadow(
              color: color!.withValues(alpha: 0.4),
              blurRadius: 8,
            ),
          ] : null,
        ),
        child: glyph ??
            (colorBar == null
                ? Icon(
                    icon,
                    color: isColorButton
                        ? _getContrastColor(color!)
                        : (isSelected ? Colors.white : _ink),
                    size: 20,
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: isSelected ? Colors.white : _ink, size: 18),
                      const SizedBox(height: 3),
                      // the colour it paints in (outlined so pale colours show)
                      Container(
                        width: 20,
                        height: 5,
                        decoration: BoxDecoration(
                          color: colorBar,
                          borderRadius: BorderRadius.circular(2.5),
                          border: Border.all(
                            color: isSelected
                                ? Colors.white.withValues(alpha: 0.7)
                                : _ink.withValues(alpha: 0.3),
                            width: 0.8,
                          ),
                        ),
                      ),
                    ],
                  )),
      ),
    );
    final tipped = tooltip == null ? button : Tooltip(message: tooltip!, child: button);
    // the active tool is raised, as the pills are
    final withTip = _Lifted(active: isSelected, radius: 22, child: tipped);
    if (!badge) return withTip;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(
          right: 1,
          top: 1,
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: AppTheme.accent,
              shape: BoxShape.circle,
              border: Border.all(color: _paper, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  Color _getContrastColor(Color color) {
    final luminance = color.computeLuminance();
    return luminance > 0.5 ? Colors.black : Colors.white;
  }
}

/// A simple eraser: a tilted block with a band across it.
class _EraserGlyph extends StatelessWidget {
  final Color color;
  const _EraserGlyph({required this.color});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(22, 22), painter: _EraserPainter(color));
}

class _EraserPainter extends CustomPainter {
  final Color color;
  _EraserPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.7);
    final body = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-9, -4.5, 18, 9), const Radius.circular(2));
    final outline = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    // the rubber end is filled
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(-9, -5, 7, 10));
    canvas.drawRRect(body, Paint()..color = color);
    canvas.restore();
    canvas.drawRRect(body, outline);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EraserPainter old) => old.color != color;
}


/// A pill split in two: the tool (selects it) and a swatch of the colour it
/// paints in (opens its colour panel). Side by side in a row, stacked in a
/// column.
class _SplitToolButton extends StatelessWidget {
  final IconData icon;
  /// Drawn in place of [icon] (e.g. the chosen shape).
  final Widget? glyph;
  final String label;
  final Color swatch;
  /// Shown in the pill instead of [swatch] (the fill's photo).
  final Uint8List? swatchImage;
  final double swatchOpacity;
  final bool vertical;
  final bool isSelected;
  final VoidCallback onTool;
  final VoidCallback onSwatch;

  const _SplitToolButton({
    required this.icon,
    this.glyph,
    required this.label,
    required this.swatch,
    this.swatchImage,
    this.swatchOpacity = 1,
    required this.vertical,
    required this.isSelected,
    required this.onTool,
    required this.onSwatch,
  });

  static const _d = 44.0; // the tool's circle
  static const _c = 14.0; // the colour crescent beside (or under) it

  @override
  Widget build(BuildContext context) {
    final tool = Tooltip(
      message: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTool,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: _d,
          height: _d,
          decoration: BoxDecoration(
            // its own round button inside the coloured pill
            color: isSelected ? _selFill : _paper,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: glyph ?? Icon(icon, size: 20, color: isSelected ? Colors.white : _ink),
          ),
        ),
      ),
    );
    // the crescent shows the tool's colour; it also opens the tool's panel
    final crescent = Tooltip(
      message: '$label colour',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSwatch,
        child: SizedBox(width: vertical ? _d : _c, height: vertical ? _c : _d),
      ),
    );
    // The pill (outline included) is the tool's colour; the tool's round
    // button sits at one end, so the colour shows as a crescent out to the
    // pill's edge. Over the toolbar's paper, so see-through colours show
    // as they would draw. A very pale colour gets a faint ink edge.
    final pale = Color.alphaBlend(swatch, _paper).computeLuminance() > 0.8;
    return _Lifted(
      active: isSelected,
      radius: _d / 2 + 2,
      child: Container(
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(_d / 2 + 2),
        boxShadow: pale ? [BoxShadow(color: _ink.withValues(alpha: 0.25), spreadRadius: 0.8)] : null,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: swatchImage == null ? swatch : null,
          image: swatchImage == null
              ? null
              : DecorationImage(image: MemoryImage(swatchImage!), fit: BoxFit.cover, opacity: swatchOpacity),
          borderRadius: BorderRadius.circular(_d / 2 + 2),
        ),
        // the edge round the button is the fill itself: one colour throughout
        padding: const EdgeInsets.all(2),
        child: Flex(
          direction: vertical ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: [tool, crescent],
        ),
      ),
    ),
    );
  }
}

/// The active tool, raised off the toolbar: a little bigger, with a soft
/// shadow (animated as the tool changes).
class _Lifted extends StatelessWidget {
  final bool active;
  final double radius;
  final Widget child;

  const _Lifted({required this.active, required this.radius, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: active ? 1.06 : 1.0,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: active ? 0.28 : 0),
              blurRadius: active ? 10 : 0,
              offset: Offset(0, active ? 3 : 0),
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}

/// The lasso: a dashed loop, with a knot and a trailing rope.
class _LassoGlyph extends CustomPainter {
  final Color colour;
  _LassoGlyph(this.colour);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pen = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    // the loop, dashed
    final loop = Path()..addOval(Rect.fromLTWH(w * 0.08, h * 0.06, w * 0.84, h * 0.56));
    for (final m in loop.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 4.2) {
        canvas.drawPath(m.extractPath(d, d + 2.4), pen);
      }
    }
    // the knot where the rope meets the loop, and the rope trailing away
    final knot = Offset(w * 0.32, h * 0.58);
    canvas.drawCircle(knot, 1.8, Paint()..color = colour);
    canvas.drawPath(
      Path()
        ..moveTo(knot.dx, knot.dy)
        ..quadraticBezierTo(w * 0.12, h * 0.78, w * 0.28, h * 0.98),
      pen,
    );
  }

  @override
  bool shouldRepaint(covariant _LassoGlyph old) => old.colour != colour;
}

/// A paper's look: its colour (Plain: the app's sheet) with its grain.
class _PaperSwatch extends StatelessWidget {
  final PaperGround ground;
  final double size;
  final Color sheet;
  final Color ink;
  const _PaperSwatch({required this.ground, required this.size, required this.sheet, required this.ink});

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _PaperSwatchPainter(ground, sheet, ink),
      );
}

class _PaperSwatchPainter extends CustomPainter {
  final PaperGround ground;
  final Color sheet, ink;
  _PaperSwatchPainter(this.ground, this.sheet, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width * 0.2));
    canvas.drawRRect(r, Paint()..color = ground.colour ?? sheet);
    final tile = ground.tile;
    if (tile != null) {
      canvas.save();
      canvas.clipRRect(r);
      canvas.drawPaint(Paint()
        ..shader = ground.grainShader()
        ..color = Color.fromRGBO(0, 0, 0, ground.grainStrength));
      canvas.restore();
    }
    canvas.drawRRect(r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ink.withValues(alpha: 0.2));
  }

  @override
  bool shouldRepaint(covariant _PaperSwatchPainter old) =>
      old.ground != ground || old.sheet != sheet || old.ink != ink || old.ground.tile == null;
}
