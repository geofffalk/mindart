import 'package:flutter/services.dart';
import '../utils/drawing_image.dart';
import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../models/brush_settings.dart';
import '../services/database_service.dart';
import '../widgets/paint_canvas.dart';
import '../widgets/hsl_color_picker.dart';
import '../widgets/audio_record_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:typed_data';

/// Paint screen for drawing during meditation
/// Ink and paper, matching the rest of the app.
// Neon: soft white icons, cyan only as a quiet highlight.
Color get _ink => AppTheme.isNeon ? const Color(0xFFD3DEE9) : AppTheme.primary;
Color get _selFill =>
    AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.16) : AppTheme.primary;
Color get _selBorder =>
    AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.55) : AppTheme.primary;
Color get _paper => AppTheme.surface;
// plain frame around the sheet
Color get _chrome => AppTheme.isNeon ? const Color(0xFF0B111B) : const Color(0xFFF4F1EA);

class PaintScreen extends StatefulWidget {
  final int meditationId;
  final String meditationTitle;
  final int sessionTime;
  final int drawingIndex;
  final String? drawingName;

  /// Shown under the drawing (e.g. the zoomed-in part of the body being
  /// drawn on). Display only: it is not part of the saved drawing.
  final Widget? underlay;

  const PaintScreen({
    super.key,
    required this.meditationId,
    required this.meditationTitle,
    required this.sessionTime,
    required this.drawingIndex,
    this.drawingName,
    this.underlay,
  });

  @override
  State<PaintScreen> createState() => _PaintScreenState();
}

class _PaintScreenState extends State<PaintScreen> with SingleTickerProviderStateMixin {
  final GlobalKey<PaintCanvasState> _canvasKey = GlobalKey();
  final DatabaseService _databaseService = DatabaseService();
  
  BrushSettings _brushSettings = BrushSettings.forStyle(BrushStyle.pen);
  // Each tool keeps its own settings (remembered between drawings).
  Color _penColor = Colors.black;
  double _penOpacity = 1.0;
  double _penSize = BrushStyle.pen.defaultSize;
  Color _fillColor = Colors.black;
  double _fillOpacity = 1.0;
  double _eraserSize = BrushStyle.eraser.defaultSize;
  List<Color> _recentColors = []; // shared by pen and fill
  bool _isSaving = false;
  bool _isToolbarExpanded = false;
  Offset _toolbarPosition = const Offset(16, double.infinity); // Will be positioned at bottom
  double _lastScale = 1.0; // Track pinch gesture scale
  
  late AnimationController _toolbarAnimController;
  late Animation<double> _toolbarAnimation;
  Uint8List? _audioData;

  @override
  void initState() {
    super.initState();
    _toolbarAnimController = AnimationController(
      duration: const Duration(milliseconds: 250),
      vsync: this,
    );
    _toolbarAnimation = CurvedAnimation(
      parent: _toolbarAnimController,
      curve: Curves.easeOutCubic,
    );
    
    // Load each tool's saved settings
    _loadToolSettings();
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
    _toolbarAnimController.dispose();
    super.dispose();
  }

  
  Future<void> _loadToolSettings() async {
    final prefs = await SharedPreferences.getInstance();
    // the old single colour seeds both tools
    final legacy = prefs.getInt('brush_color');
    Color? c(String k) {
      final v = prefs.getInt(k) ?? legacy;
      return v == null ? null : Color(v);
    }
    if (!mounted) return;
    setState(() {
      _penColor = c('pen_color') ?? _penColor;
      _penOpacity = prefs.getDouble('pen_opacity') ?? _penOpacity;
      _penSize = prefs.getDouble('pen_size') ?? _penSize;
      _fillColor = c('fill_color') ?? _fillColor;
      _fillOpacity = prefs.getDouble('fill_opacity') ?? _fillOpacity;
      _eraserSize = prefs.getDouble('eraser_size') ?? _eraserSize;
      _recentColors = (prefs.getStringList('recent_colors') ?? [])
          .map((v) => Color(int.parse(v)))
          .toList();
    });
    _applyTool(_brushSettings.style);
  }

  Future<void> _saveToolSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('pen_color', _penColor.toARGB32());
    await prefs.setDouble('pen_opacity', _penOpacity);
    await prefs.setDouble('pen_size', _penSize);
    await prefs.setInt('fill_color', _fillColor.toARGB32());
    await prefs.setDouble('fill_opacity', _fillOpacity);
    await prefs.setDouble('eraser_size', _eraserSize);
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
    final settings = switch (style) {
      BrushStyle.fill => base.copyWith(color: _fillColor, opacity: _fillOpacity),
      BrushStyle.eraser => base.copyWith(size: _eraserSize),
      _ => base.copyWith(color: _penColor, opacity: _penOpacity, size: _penSize),
    };
    setState(() => _brushSettings = settings);
    _canvasKey.currentState?.brushSettings = settings;
  }

  /// Tap a tool to choose it; tap the chosen tool again for its settings.
  void _onToolTap(BrushStyle style) {
    if (_brushSettings.style == style) {
      _openToolPanel(style);
    } else {
      _applyTool(style);
    }
  }

  Future<void> _openToolPanel(BrushStyle style) async {
    if (style == BrushStyle.eraser) {
      final size = await showSizeSheet(context, title: 'Eraser size', value: _eraserSize);
      if (size != null) _eraserSize = size;
    } else {
      final fill = style == BrushStyle.fill;
      final result = await showAdvancedColorPicker(
        context,
        title: fill ? 'Fill' : 'Pen',
        currentColor: fill ? _fillColor : _penColor,
        currentOpacity: fill ? _fillOpacity : _penOpacity,
        currentThickness: _penSize,
        showThickness: !fill,
        recentColors: _recentColors,
      );
      if (result == null) return;
      final (color, opacity, thickness) = result;
      if (fill) {
        _fillColor = color;
        _fillOpacity = opacity;
      } else {
        _penColor = color;
        _penOpacity = opacity;
        _penSize = thickness;
      }
      _addRecent(color);
    }
    if (!mounted) return;
    _applyTool(style); // the tool you adjusted stays selected
    _saveToolSettings();
  }

  void _toggleToolbar() {
    setState(() => _isToolbarExpanded = !_isToolbarExpanded);
    if (_isToolbarExpanded) {
      _toolbarAnimController.forward();
    } else {
      _toolbarAnimController.reverse();
    }
  }

  void _onRecordAudio() async {
    final result = await showVoiceNoteSheet(context, initialData: _audioData);
    if (result != null && mounted) {
      setState(() => _audioData = result);
    }
  }

  void _onSizeChanged(double size) {
    setState(() {
      _brushSettings = _brushSettings.copyWith(size: size);
    });
    _canvasKey.currentState?.brushSettings = _brushSettings;
  }

  void _onOpacityChanged(double opacity) {
    setState(() {
      _brushSettings = _brushSettings.copyWith(opacity: opacity);
    });
    _canvasKey.currentState?.brushSettings = _brushSettings;
  }

  void _onUndo() {
    _canvasKey.currentState?.undo();
    // Force rebuild to show updated canvas
    setState(() {});
  }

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


  Future<void> _onSave() async {
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      final imageData = await _canvasKey.currentState?.export();
      
      if (imageData != null) {
        await _databaseService.saveDrawing(
          meditationId: widget.meditationId,
          meditationTitle: widget.meditationTitle,
          sessionTime: widget.sessionTime,
          drawingIndex: widget.drawingIndex,
          drawingName: widget.drawingName,
          drawing: imageData,
          audio: _audioData,
        );

        // prepare the version shown back in the meditation (no sheet colour,
        // cropped to the drawing) before leaving, so it can appear at once
        final display = await extractDrawing(imageData);
        if (mounted) {
          Navigator.of(context).pop((true, display));
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to save drawing')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final pad = MediaQuery.of(context).padding;
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    return DecoratedBox(
      decoration: BoxDecoration(color: _chrome),
      child: Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: false,
      appBar: landscape ? null : AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _ink,
        systemOverlayStyle: AppTheme.statusBarStyle,
        iconTheme: IconThemeData(color: _ink),
        leading: IconButton(
          icon: Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.drawingName ?? 'Your Expression',
          style: TextStyle(fontSize: 16, color: _ink, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(icon: Icon(Icons.undo), onPressed: _onUndo, tooltip: 'Undo'),
          IconButton(icon: const Icon(Icons.delete_outline), onPressed: _onClear, tooltip: 'Clear'),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: _isSaving ? null : _onSave,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check, color: Colors.white),
              label: const Text('Save',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              style: TextButton.styleFrom(
                backgroundColor: _selFill,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: AppTheme.isNeon ? BorderSide(color: _selBorder) : BorderSide.none,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // the drawing sheet, lying on the textured paper
          Positioned.fill(
            child: Padding(
              // landscape: tools down the right-hand side, so the sheet
              // keeps the full height
              padding: landscape
                  ? EdgeInsets.fromLTRB(10 + 76 + pad.left, 10, 10 + 64 + pad.right, 10 + bottomInset)
                  : EdgeInsets.fromLTRB(14, 4, 14, bottomInset + 96),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF3B3326).withValues(alpha: 0.16),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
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
                      Positioned.fill(child: PaintCanvas(key: _canvasKey)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // landscape: close / undo / clear / save down the right side, and the
          // body area's name as a small label on the sheet (not saved)
          if (landscape)
            Positioned(
              right: 8 + pad.right,
              top: 10,
              bottom: 10 + bottomInset,
              child: Center(child: _buildActionRail()),
            ),
          if (landscape && widget.drawingName != null)
            Positioned(
              left: 10 + 76 + pad.left + 12,
              top: 18,
              child: IgnorePointer(
                child: Text(
                  widget.drawingName!,
                  style: TextStyle(fontSize: 13, color: _ink.withValues(alpha: 0.6), fontWeight: FontWeight.w600),
                ),
              ),
            ),
          // toolbar: at the bottom, or down the left side in landscape
          if (landscape)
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
    );
  }

  Widget _buildFloatingToolbar() {
    return AnimatedBuilder(
      animation: _toolbarAnimation,
      builder: (context, _) {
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
              // Expanded options (sliders)
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                child: SizeTransition(
                  sizeFactor: _toolbarAnimation,
                  child: _buildExpandedOptions(),
                ),
              ),
              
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
          icon: Icon(icon, color: _ink),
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
            action(Icons.close, 'Close', () => Navigator.of(context).pop()),
            action(Icons.undo, 'Undo', _onUndo),
            action(Icons.delete_outline, 'Clear', _onClear),
            const SizedBox(height: 6),
            Material(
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
            ),
          ],
        ),
      ),
    );
  }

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

  Widget _buildMainToolbarRow({bool vertical = false}) {
    return Container(
      padding: vertical
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 8)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Flex(
        direction: vertical ? Axis.vertical : Axis.horizontal,
        mainAxisSize: vertical ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        spacing: vertical ? 6 : 0,
        children: [
          // Pen and fill: split pills. The tool half selects it; the swatch
          // half shows its colour and opens its own panel.
          _SplitToolButton(
            icon: Icons.edit,
            label: 'Pen',
            swatch: _penColor.withValues(alpha: _penOpacity),
            vertical: vertical,
            isSelected: _brushSettings.style == BrushStyle.pen,
            onTool: () => _onToolTap(BrushStyle.pen),
            onSwatch: () => _openToolPanel(BrushStyle.pen),
          ),
          _SplitToolButton(
            icon: Icons.format_color_fill,
            label: 'Fill',
            swatch: _fillColor.withValues(alpha: _fillOpacity),
            vertical: vertical,
            isSelected: _brushSettings.style == BrushStyle.fill,
            onTool: () => _onToolTap(BrushStyle.fill),
            onSwatch: () => _openToolPanel(BrushStyle.fill),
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

          // Audio Note button
          // a crimson dot shows a note is attached
          _ToolButton(
            icon: _audioData != null ? Icons.mic : Icons.mic_none,
            badge: _audioData != null,
            onTap: _onRecordAudio,
          ),
        ],
      ),
    );
  }

  Widget _buildExpandedOptions() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
        ),
      ),
      child: Column(
        children: [
          // Thickness slider
          _SliderRow(
            icon: Icons.line_weight,
            label: 'Thickness',
            value: _brushSettings.size,
            min: 1,
            max: 100,
            displayValue: '${_brushSettings.size.round()}',
            onChanged: _onSizeChanged,
          ),
          const SizedBox(height: 8),
          
          // Opacity slider
          _SliderRow(
            icon: Icons.opacity,
            label: 'Opacity',
            value: _brushSettings.opacity,
            min: 0.1,
            max: 1.0,
            displayValue: '${(_brushSettings.opacity * 100).round()}%',
            onChanged: _onOpacityChanged,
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
    final withTip = tooltip == null ? button : Tooltip(message: tooltip!, child: button);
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

class _SliderRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final double value;
  final double min;
  final double max;
  final String displayValue;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.displayValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.inkTextSoft, size: 18),
        const SizedBox(width: 8),
        SizedBox(
          width: 60,
          child: Text(
            label,
            style: TextStyle(color: AppTheme.inkText, fontSize: 12),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              activeColor: _ink,
              inactiveColor: Colors.black12,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            displayValue,
            style: TextStyle(color: AppTheme.inkText, fontSize: 12),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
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
  final String label;
  final Color swatch;
  final bool vertical;
  final bool isSelected;
  final VoidCallback onTool;
  final VoidCallback onSwatch;

  const _SplitToolButton({
    required this.icon,
    required this.label,
    required this.swatch,
    required this.vertical,
    required this.isSelected,
    required this.onTool,
    required this.onSwatch,
  });

  @override
  Widget build(BuildContext context) {
    const d = 44.0;
    final tool = Tooltip(
      message: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTool,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: d,
          height: d,
          decoration: BoxDecoration(
            color: isSelected ? _selFill : Colors.transparent,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 20, color: isSelected ? Colors.white : _ink),
        ),
      ),
    );
    final colour = Tooltip(
      message: '$label colour',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSwatch,
        child: SizedBox(
          width: d,
          height: d,
          child: Center(
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: swatch,
                shape: BoxShape.circle,
                // outlined, so pale colours (and white) still show
                border: Border.all(color: _ink.withValues(alpha: 0.35), width: 1),
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(d / 2 + 2),
        border: Border.all(
          color: isSelected
              ? _selBorder
              : (AppTheme.isNeon ? Colors.white.withValues(alpha: 0.10) : Colors.black.withValues(alpha: 0.15)),
          width: isSelected ? 2 : 1,
        ),
      ),
      child: Flex(
        direction: vertical ? Axis.vertical : Axis.horizontal,
        mainAxisSize: MainAxisSize.min,
        children: [tool, colour],
      ),
    );
  }
}
