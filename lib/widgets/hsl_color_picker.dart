import 'dart:math' as math;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../models/brush_settings.dart';
import '../models/feeling_palettes.dart';

/// Advanced HSL color picker with opacity and thickness controls
class HSLColorPicker extends StatefulWidget {
  final Color initialColor;
  final double initialOpacity;
  final double initialThickness;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<double> onThicknessChanged;
  final List<Color> recentColors;
  /// Thickness applies to strokes only (not the fill tool).
  final bool showThickness;
  /// Heading inside the card (e.g. "Pen"), plain text, not a button.
  final String? title;
  /// The pen's nib (pen / pencil / brush); the choice is shown only when set.
  final BrushNib? initialNib;
  final ValueChanged<BrushNib>? onNibChanged;
  /// A tool's own options (text: font, size, style; shape: kind, fill),
  /// shown above the colours.
  final Widget? options;
  /// Label for the thickness slider (e.g. "Line width" for shapes).
  final String thicknessLabel;
  /// When true, the colour controls hide (the fill tool filling with a photo
  /// keeps only its opacity).
  final ValueListenable<bool>? colourHidden;
  /// Advanced: the eyedropper button (pick a colour from the drawing).
  final VoidCallback? onEyedropper;
  
  const HSLColorPicker({
    super.key,
    required this.initialColor,
    this.initialOpacity = 1.0,
    this.initialThickness = 8.0,
    required this.onColorChanged,
    required this.onOpacityChanged,
    required this.onThicknessChanged,
    this.recentColors = const [],
    this.showThickness = true,
    this.title,
    this.initialNib,
    this.onNibChanged,
    this.options,
    this.thicknessLabel = 'Thickness',
    this.colourHidden,
    this.onEyedropper,
  });

  @override
  State<HSLColorPicker> createState() => _HSLColorPickerState();
}

class _HSLColorPickerState extends State<HSLColorPicker> {
  late HSLColor _hslColor;
  late double _opacity;
  late double _thickness;
  BrushNib? _nib;
  final TextEditingController _hexController = TextEditingController();
  double? _cachedWidth;
  
  @override
  void initState() {
    super.initState();
    _hslColor = HSLColor.fromColor(widget.initialColor);
    _opacity = widget.initialOpacity;
    _thickness = widget.initialThickness;
    _nib = widget.initialNib;
    _updateHexField();
    widget.colourHidden?.addListener(_onHiddenChanged);
  }

  void _onHiddenChanged() => setState(() {});
  
  void _updateHexField() {
    final color = _hslColor.toColor();
    _hexController.text = _colorToHex(color).toUpperCase();
  }
  
  String _colorToHex(Color color) {
    // Use normalized values and convert to 0-255 range
    final r = (color.r * 255).round().clamp(0, 255);
    final g = (color.g * 255).round().clamp(0, 255);
    final b = (color.b * 255).round().clamp(0, 255);
    return '${r.toRadixString(16).padLeft(2, '0')}'
        '${g.toRadixString(16).padLeft(2, '0')}'
        '${b.toRadixString(16).padLeft(2, '0')}';
  }
  
  Color _hexToColor(String hex) {
    hex = hex.replaceAll('#', '');
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    return Color(int.parse(hex, radix: 16));
  }
  
  void _onHueChanged(double hue) {
    setState(() {
      var c = _hslColor.withHue(hue);
      // Black, white and greys have no colour for the hue to change (the
      // marker sits in a corner and nothing happens). Choosing a hue then
      // brings in a clear colour of that hue, keeping a dark or light
      // grey's lightness.
      final noColour = c.saturation < 0.08 || c.lightness < 0.06 || c.lightness > 0.94;
      if (noColour) {
        c = c
            .withSaturation(c.saturation < 0.8 ? 0.8 : c.saturation)
            .withLightness(c.lightness < 0.06 || c.lightness > 0.94 ? 0.5 : c.lightness);
      }
      _hslColor = c;
      _updateHexField();
    });
    widget.onColorChanged(_hslColor.toColor());
  }
  
  void _onSaturationLightnessChanged(Offset position, Size size) {
    final saturation = (position.dx / size.width).clamp(0.0, 1.0);
    final lightness = 1.0 - (position.dy / size.height).clamp(0.0, 1.0);
    setState(() {
      _hslColor = _hslColor.withSaturation(saturation).withLightness(lightness);
      _updateHexField();
    });
    widget.onColorChanged(_hslColor.toColor());
  }
  
  void _onOpacityChanged(double value) {
    setState(() => _opacity = value);
    widget.onOpacityChanged(value);
  }
  
  void _onThicknessChanged(double value) {
    setState(() => _thickness = value);
    widget.onThicknessChanged(value);
  }
  
  void _onHexSubmitted(String hex) {
    try {
      final color = _hexToColor(hex);
      setState(() {
        _hslColor = HSLColor.fromColor(color);
      });
      widget.onColorChanged(color);
    } catch (_) {
      _updateHexField();
    }
  }
  
  void _selectRecentColor(Color color) {
    setState(() {
      _hslColor = HSLColor.fromColor(color);
      _updateHexField();
    });
    widget.onColorChanged(color);
  }

  /// No colour to choose: hidden by the caller, or the Smudge nib (it
  /// moves the paint that's there and lays none of its own).
  bool get _noColour => (widget.colourHidden?.value ?? false) || _nib == BrushNib.smudge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // heading, with the colour as it will draw (opacity included):
          // always in view, however much of the panel fits on the screen
          Row(
            children: [
              Expanded(
                child: Text(
                  _nib == BrushNib.smudge ? 'Smudge' : widget.title ?? 'Colour',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppTheme.inkText,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              if (widget.onEyedropper != null && !_noColour)
                IconButton(
                  tooltip: 'Pick a colour from the drawing',
                  icon: Icon(Icons.colorize, color: AppTheme.inkText),
                  onPressed: widget.onEyedropper,
                ),
              if (!_noColour)
                Semantics(
                  label: 'Chosen colour',
                  child: Container(
                    width: 40,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _hslColor.toColor().withValues(alpha: _opacity),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.inkText.withValues(alpha: 0.25)),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Pen / Pencil / Brush (pen tool only)
          if (_nib != null) ...[
            _buildNibChoice(),
            const SizedBox(height: 16),
          ],
          if (widget.options != null) ...[
            widget.options!,
            const SizedBox(height: 16),
          ],
          if (!_noColour) ...[
            // colours by feeling: a mood's six, to pick from
            _buildFeelings(),
            const SizedBox(height: 16),
            // Saturation/Lightness square
            _buildSaturationLightnessSquare(),
            const SizedBox(height: 16),

            // Hue slider
            _buildHueSlider(),
            const SizedBox(height: 16),
          ],
          
          // Opacity slider (not for smudging: it lays no paint)
          if (_nib != BrushNib.smudge) ...[
            _buildOpacitySlider(),
            const SizedBox(height: 16),
          ],
          
          // Thickness slider (strokes only)
          if (widget.showThickness) ...[
            _buildThicknessSlider(),
            const SizedBox(height: 16),
          ],
          
          if (!_noColour) ...[
          // Preview and hex input row
          _buildPreviewAndHexRow(),
          
          // Recent colors
          if (widget.recentColors.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildRecentColors(),
          ],
          ],
        ],
      ),
    );
  }
  
  Widget _buildSaturationLightnessSquare() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, 150);
        void pick(Offset p) => _onSaturationLightnessChanged(p, size);
        // A swipe up or down that happens to start here moves the sheet and
        // leaves the colour alone (user). A tap picks; so does a drag begun
        // sideways, or after a short hold, which then follows the finger
        // every way.
        return RawGestureDetector(
          key: const ValueKey('colour-map'),
          behavior: HitTestBehavior.opaque,
          gestures: {
            TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (g) => g.onTapUp = (d) => pick(d.localPosition),
            ),
            HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
              HorizontalDragGestureRecognizer.new,
              (g) => g
                ..onStart = ((d) => pick(d.localPosition))
                ..onUpdate = ((d) => pick(d.localPosition)),
            ),
            LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 250)),
              (g) => g
                ..onLongPressStart = ((d) => pick(d.localPosition))
                ..onLongPressMoveUpdate = ((d) => pick(d.localPosition)),
            ),
          },
          child: Container(
            height: size.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  HSLColor.fromAHSL(1, _hslColor.hue, 0, 0.5).toColor(),
                  HSLColor.fromAHSL(1, _hslColor.hue, 1, 0.5).toColor(),
                ],
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.transparent, Colors.black],
                  stops: [0.0, 0.5, 1.0],
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: _hslColor.saturation * size.width - 10,
                    top: (1 - _hslColor.lightness) * size.height - 10,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _hslColor.toColor(),
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(77),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
  
  Widget _buildHueSlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hue',
          style: TextStyle(
            fontSize: 12,
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            _cachedWidth = constraints.maxWidth;
            final width = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              // (on lifting: a swipe up or down from here mustn't change it)
              onTapUp: (details) => _updateHueFromPosition(details.localPosition.dx, width),
              onHorizontalDragStart: (details) => _updateHueFromPosition(details.localPosition.dx, width),
              onHorizontalDragUpdate: (details) => _updateHueFromPosition(details.localPosition.dx, width),
              child: Container(
                height: 24,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFFF0000),
                      Color(0xFFFFFF00),
                      Color(0xFF00FF00),
                      Color(0xFF00FFFF),
                      Color(0xFF0000FF),
                      Color(0xFFFF00FF),
                      Color(0xFFFF0000),
                    ],
                  ),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: (_hslColor.hue / 360) * constraints.maxWidth - 6,
                      top: -2,
                      child: Container(
                        width: 12,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.grey.shade300),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(51),
                              blurRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
  
  void _updateHueFromPosition(double dx, double width) {
    final hue = (dx / width * 360).clamp(0.0, 360.0);
    _onHueChanged(hue);
  }
  
  Widget _buildOpacitySlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Opacity',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              '${(_opacity * 100).round()}%',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 8,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
          ),
          child: Slider(
            // flush with the labels, hue bar and hex field
            padding: const EdgeInsets.symmetric(vertical: 10),
            value: _opacity,
            onChanged: _onOpacityChanged,
            activeColor: AppTheme.primary,
            inactiveColor: AppTheme.divider,
          ),
        ),
      ],
    );
  }
  
  /// Three equal choices; the chosen one is filled.
  /// The nibs as a grid (three across, five on wide panels); the chosen
  /// one is filled. Every label shares one size: if the widest wouldn't
  /// fit, they all shrink alike.
  Widget _buildNibChoice() {
    return LayoutBuilder(builder: (context, box) {
      const spacing = 8.0;
      final cols = box.maxWidth >= 480 ? 5 : 3;
      final itemW = (box.maxWidth - spacing * (cols - 1)) / cols;
      const base = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
      final scaler = MediaQuery.textScalerOf(context);
      var widest = 0.0;
      for (final nib in BrushNib.values) {
        final tp = TextPainter(text: TextSpan(text: nib.displayName, style: base), textDirection: TextDirection.ltr,
            textScaler: scaler)
          ..layout();
        widest = math.max(widest, tp.width);
      }
      final fit = math.min(1.0, (itemW - 10) / math.max(1, widest));
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final nib in BrushNib.values)
            SizedBox(
              width: itemW,
              child: Material(
                color: _nib == nib ? AppTheme.primary : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: _nib == nib ? AppTheme.primary : AppTheme.divider),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    setState(() => _nib = nib);
                    widget.onNibChanged?.call(nib);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(nib.icon, size: 22, color: _nib == nib ? Colors.white : AppTheme.inkText),
                        const SizedBox(height: 2),
                        Text(
                          nib.displayName,
                          maxLines: 1,
                          softWrap: false,
                          style: base.copyWith(
                            fontSize: base.fontSize! * fit,
                            color: _nib == nib ? Colors.white : AppTheme.inkText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _buildThicknessSlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              widget.thicknessLabel,
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              '${_thickness.round()}',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 8,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
          ),
          child: Slider(
            // flush with the labels, hue bar and hex field
            padding: const EdgeInsets.symmetric(vertical: 10),
            value: _thickness,
            min: 1,
            max: 100,
            onChanged: _onThicknessChanged,
            activeColor: AppTheme.primary,
            inactiveColor: AppTheme.divider,
          ),
        ),
      ],
    );
  }
  
  Widget _buildPreviewAndHexRow() {
    return Row(
      children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: _hslColor.toColor().withAlpha((_opacity * 255).round()),
            border: Border.all(color: AppTheme.divider),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: TextField(
            controller: _hexController,
            decoration: InputDecoration(
              labelText: 'Hex',
              prefixText: '#',
              labelStyle: TextStyle(color: AppTheme.textSecondary),
              floatingLabelStyle: TextStyle(color: AppTheme.inkText),
              prefixStyle: TextStyle(color: AppTheme.inkTextMuted),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppTheme.inkTextMuted),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppTheme.inkText, width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            cursorColor: AppTheme.inkText,
            style: TextStyle(color: AppTheme.inkText, letterSpacing: 1),
            onSubmitted: _onHexSubmitted,
          ),
        ),
      ],
    );
  }
  
  /// The mood that's open (its colours showing), if any.
  FeelingPalette? _mood;

  /// Mood chips (Calm, Joy, Anger...) in a scrolling row; tapping one shows
  /// its six colours beneath, tapping it again closes them.
  Widget _buildFeelings() {
    final mood = _mood;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              for (final p in FeelingPalette.all)
                Semantics(
                  button: true,
                  selected: p == mood,
                  child: Material(
                    color: p == mood ? AppTheme.primary : Colors.transparent,
                    shape: StadiumBorder(side: BorderSide(color: p == mood ? AppTheme.primary : AppTheme.divider)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _mood = p == mood ? null : p),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            // a hint of the mood's colours
                            for (final c in p.colours.take(3))
                              Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                            Text(p.name,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: p == mood ? Colors.white : AppTheme.inkText)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (mood != null) ...[
          const SizedBox(height: 10),
          Row(
            spacing: 8,
            children: [
              for (final c in mood.colours)
                Expanded(
                  child: Semantics(
                    button: true,
                    label: '${mood.name} colour',
                    child: GestureDetector(
                      onTap: () => _selectRecentColor(c),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: c.toARGB32() == _hslColor.toColor().toARGB32() ? AppTheme.primary : AppTheme.divider,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildRecentColors() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recent Colors',
          style: TextStyle(
            fontSize: 12,
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: widget.recentColors.take(8).map((color) {
            return GestureDetector(
              onTap: () => _selectRecentColor(color),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: color == _hslColor.toColor() 
                        ? AppTheme.primary 
                        : AppTheme.divider,
                    width: 2,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
  
  @override
  void dispose() {
    widget.colourHidden?.removeListener(_onHiddenChanged);
    _hexController.dispose();
    super.dispose();
  }
}

/// Show advanced HSL color picker dialog
/// Returns (Color, opacity, thickness, nib); nib is null unless [currentNib]
/// How big a drawing-screen panel may be: not full width in landscape, and
/// never so tall that it covers the top bar (its Done button would sit over
/// the Save button, under the status bar, where taps can miss it). Taller
/// contents scroll.
BoxConstraints panelConstraints(BuildContext context) {
  final mq = MediaQuery.of(context);
  final landscape = mq.size.width > mq.size.height;
  final top = mq.padding.top + (landscape ? 8 : kToolbarHeight + 8);
  return BoxConstraints(maxWidth: 560, maxHeight: mq.size.height - top);
}

/// was given (the pen's panel shows the Pen / Pencil / Brush choice).
Future<(Color, double, double, BrushNib?)?> showAdvancedColorPicker(
  BuildContext context, {
  required Color currentColor,
  double currentOpacity = 1.0,
  double currentThickness = 8.0,
  List<Color> recentColors = const [],
  bool showThickness = true,
  String? title,
  BrushNib? currentNib,
  Widget? options,
  String thicknessLabel = 'Thickness',
  ValueListenable<bool>? colourHidden,
  /// Advanced: set true when the eyedropper is tapped (the panel closes so
  /// the drawing can be tapped).
  ValueNotifier<bool>? pickRequest,
}) async {
  BrushNib? selectedNib = currentNib;
  Color selectedColor = currentColor;
  double selectedOpacity = currentOpacity;
  double selectedThickness = currentThickness;
  
  final result = await showModalBottomSheet<(Color, double, double, BrushNib?)?>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    constraints: panelConstraints(context), // the contents scroll if taller
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: StatefulBuilder(
        builder: (context, setState) {
          void done() => Navigator.of(context).pop((selectedColor, selectedOpacity, selectedThickness, selectedNib));
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // pinned header: handle and a clear Done (the rest scrolls on
              // short landscape screens, where swiping down can't close it)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    GestureDetector(
                      onTap: done,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 22),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.surface,
                          foregroundColor: AppTheme.inkText,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                        ),
                        onPressed: done,
                        child: const Text('Done', maxLines: 1, softWrap: false,
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: HSLColorPicker(
                          initialColor: selectedColor,
                          initialOpacity: selectedOpacity,
                          initialThickness: selectedThickness,
                          recentColors: recentColors,
                          showThickness: showThickness,
                          title: title,
                          onColorChanged: (color) => selectedColor = color,
                          onOpacityChanged: (opacity) => selectedOpacity = opacity,
                          onThicknessChanged: (thickness) => selectedThickness = thickness,
                          initialNib: selectedNib,
                          onNibChanged: (nib) => selectedNib = nib,
                          options: options,
                          thicknessLabel: thicknessLabel,
                          colourHidden: colourHidden,
                          onEyedropper: pickRequest == null
                              ? null
                              : () {
                                  pickRequest.value = true;
                                  done();
                                },
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  // If user dismissed without explicit result, return the current selection
  return result ?? (selectedColor, selectedOpacity, selectedThickness, selectedNib);
}



/// A small panel with one size slider (the eraser). Returns the new size.
Future<double?> showSizeSheet(
  BuildContext context, {
  required String title,
  required double value,
  double min = 4,
  double max = 80,
}) {
  var size = value;
  return showModalBottomSheet<double>(
    context: context,
    backgroundColor: Colors.transparent,
    constraints: panelConstraints(context),
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(title, style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.w600, fontSize: 16)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(size),
                    child: Text('Done', style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              Row(
                children: [
                  // preview of the size
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: Center(
                      child: Container(
                        width: (size / max * 52).clamp(4, 52),
                        height: (size / max * 52).clamp(4, 52),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTheme.inkTextSoft, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: size.clamp(min, max),
                      min: min,
                      max: max,
                      activeColor: AppTheme.primary,
                      inactiveColor: AppTheme.divider,
                      onChanged: (v) => setState(() => size = v),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  ).then((v) => v ?? size);
}
