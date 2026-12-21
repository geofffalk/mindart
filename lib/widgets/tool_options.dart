import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/canvas_items.dart';

/// A choice button in a tool panel: filled when chosen (as the pen's
/// Pen / Pencil / Brush choice).
class _Choice extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget Function(Color ink) child;
  final String semantics;
  final EdgeInsets padding;

  const _Choice({
    required this.selected,
    required this.onTap,
    required this.child,
    required this.semantics,
    this.padding = const EdgeInsets.symmetric(vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final ink = selected ? Colors.white : AppTheme.inkText;
    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: selected ? AppTheme.primary : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? AppTheme.primary : AppTheme.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: Center(child: child(ink))),
        ),
      ),
    );
  }
}

Widget _label(String text, [String? value]) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(text, style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w500)),
        if (value != null) Text(value, style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
      ],
    );

/// The text tool's own options: font, bold / italic and size (its colour
/// and opacity are the panel's usual controls).
class TextOptions extends StatefulWidget {
  final TextToolSettings initial;
  final ValueChanged<TextToolSettings> onChanged;

  const TextOptions({super.key, required this.initial, required this.onChanged});

  @override
  State<TextOptions> createState() => _TextOptionsState();
}

class _TextOptionsState extends State<TextOptions> {
  late TextToolSettings _s = widget.initial;

  void _set(TextToolSettings s) {
    setState(() => _s = s);
    widget.onChanged(s);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 8,
          children: [
            for (final f in TextFont.values)
              Expanded(
                child: _Choice(
                  selected: _s.font == f,
                  semantics: '${f.displayName} font',
                  onTap: () => _set(_s.copyWith(font: f)),
                  child: (ink) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Aa', style: f.style(size: 22, color: ink), maxLines: 1),
                      Text(f.displayName,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ink)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          spacing: 8,
          children: [
            SizedBox(
              width: 48,
              height: 40,
              child: _Choice(
                selected: _s.bold,
                semantics: 'Bold',
                padding: EdgeInsets.zero,
                onTap: () => _set(_s.copyWith(bold: !_s.bold)),
                child: (ink) => Icon(Icons.format_bold, color: ink),
              ),
            ),
            SizedBox(
              width: 48,
              height: 40,
              child: _Choice(
                selected: _s.italic,
                semantics: 'Italic',
                padding: EdgeInsets.zero,
                onTap: () => _set(_s.copyWith(italic: !_s.italic)),
                child: (ink) => Icon(Icons.format_italic, color: ink),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label('Size', '${_s.size.round()}'),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 6,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
                    ),
                    child: Slider(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      value: _s.size.clamp(10, 120),
                      min: 10,
                      max: 120,
                      activeColor: AppTheme.primary,
                      inactiveColor: AppTheme.divider,
                      onChanged: (v) => _set(_s.copyWith(size: v)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The shape tool's own options: which shape, and outline or filled (its
/// colour, opacity and line width are the panel's usual controls).
class ShapeOptions extends StatefulWidget {
  final ShapeToolSettings initial;
  final ValueChanged<ShapeToolSettings> onChanged;

  /// Filled shapes: Colour or Photo, as the fill tool (all optional).
  final ValueNotifier<bool>? usePhoto;
  final Uint8List? photo;
  final Future<Uint8List?> Function()? pickPhoto;
  final ValueChanged<Uint8List>? onPhoto;
  /// Set true while a filled shape uses a photo (the colour controls hide).
  final ValueNotifier<bool>? colourHidden;

  const ShapeOptions({
    super.key,
    required this.initial,
    required this.onChanged,
    this.usePhoto,
    this.photo,
    this.pickPhoto,
    this.onPhoto,
    this.colourHidden,
  });

  @override
  State<ShapeOptions> createState() => _ShapeOptionsState();
}

class _ShapeOptionsState extends State<ShapeOptions> {
  late ShapeToolSettings _s = widget.initial;

  @override
  void initState() {
    super.initState();
    widget.usePhoto?.addListener(_syncHidden);
    _syncHidden();
  }

  @override
  void dispose() {
    widget.usePhoto?.removeListener(_syncHidden);
    super.dispose();
  }

  void _syncHidden() {
    final hide = _s.filled && !_s.kind.isLine && (widget.usePhoto?.value ?? false);
    if (widget.colourHidden != null && widget.colourHidden!.value != hide) {
      // after this frame: listeners rebuild the panel
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.colourHidden!.value = hide);
    }
  }

  void _set(ShapeToolSettings s) {
    setState(() => _s = s);
    widget.onChanged(s);
    _syncHidden();
  }

  @override
  Widget build(BuildContext context) {
    const perRow = 5;
    final kinds = [for (final k in ShapeKind.values) if (!k.isSticker) k];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var row = 0; row < (kinds.length / perRow).ceil(); row++) ...[
          if (row > 0) const SizedBox(height: 8),
          Row(
            spacing: 8,
            children: [
              for (final k in kinds.skip(row * perRow).take(perRow))
                Expanded(
                  child: _Choice(
                    selected: _s.kind == k,
                    semantics: k.displayName,
                    onTap: () => _set(_s.copyWith(kind: k)),
                    child: (ink) => CustomPaint(
                      size: const Size(28, 28),
                      painter: ShapePreviewPainter(k, ink, filled: _s.filled),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Row(
          spacing: 8,
          children: [
            for (final filled in [false, true])
              Expanded(
                child: _Choice(
                  selected: _s.filled == filled && !_s.kind.isLine,
                  semantics: filled ? 'Filled' : 'Outline',
                  onTap: () => _set(_s.copyWith(filled: filled)),
                  child: (ink) => Text(filled ? 'Filled' : 'Outline',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _s.kind.isLine ? ink.withValues(alpha: 0.4) : ink)),
                ),
              ),
          ],
        ),
        // filled with a colour, or a photo
        if (_s.filled && !_s.kind.isLine && widget.usePhoto != null) ...[
          const SizedBox(height: 12),
          FillSourceOptions(
            usePhoto: widget.usePhoto!,
            photo: widget.photo,
            pickPhoto: widget.pickPhoto!,
            onPhoto: widget.onPhoto!,
          ),
        ],
      ],
    );
  }
}

/// A small picture of a shape (tool panel, toolbar).
class ShapePreviewPainter extends CustomPainter {
  final ShapeKind kind;
  final Color colour;
  final bool filled;

  ShapePreviewPainter(this.kind, this.colour, {this.filled = false});

  @override
  void paint(Canvas canvas, Size size) {
    var r = (Offset.zero & size).deflate(3);
    // wide shapes drawn wide, so an oval isn't a circle and a rectangle
    // isn't a square; squares and circles a little smaller, to look the
    // same weight as the rest
    r = switch (kind) {
      ShapeKind.ellipse || ShapeKind.rectangle =>
        Rect.fromCenter(center: r.center, width: r.width, height: r.height * 0.66),
      ShapeKind.pill => Rect.fromCenter(center: r.center, width: r.width, height: r.height * 0.5),
      ShapeKind.circle || ShapeKind.square => r.deflate(1.5),
      // stickers as they're placed, wide or tall
      final k when k.isSticker && k.aspect != 1 => k.aspect > 1
          ? Rect.fromCenter(center: r.center, width: r.width, height: r.width / k.aspect)
          : Rect.fromCenter(center: r.center, width: r.height * k.aspect, height: r.height),
      _ => r,
    };
    final a = kind.isLine ? r.bottomLeft : r.topLeft;
    final b = kind.isLine ? r.topRight : r.bottomRight;
    ShapeItem(
      kind: kind,
      a: a,
      b: b,
      color: colour,
      filled: filled,
      strokeWidth: 2,
    ).paint(canvas);
  }

  @override
  bool shouldRepaint(covariant ShapePreviewPainter old) =>
      old.kind != kind || old.colour != colour || old.filled != filled;
}

/// The fill tool's source: its colour, or a photo from the phone. With
/// Photo chosen the panel's colour controls hide (see colourHidden) and the
/// chosen photo shows, with a button to choose another.
class FillSourceOptions extends StatefulWidget {
  /// True while Photo is chosen.
  final ValueNotifier<bool> usePhoto;
  final Uint8List? photo;
  /// Opens the phone's photo picker; null if nothing was chosen.
  final Future<Uint8List?> Function() pickPhoto;
  final ValueChanged<Uint8List> onPhoto;

  const FillSourceOptions({
    super.key,
    required this.usePhoto,
    required this.photo,
    required this.pickPhoto,
    required this.onPhoto,
  });

  @override
  State<FillSourceOptions> createState() => _FillSourceOptionsState();
}

class _FillSourceOptionsState extends State<FillSourceOptions> {
  late Uint8List? _photo = widget.photo;

  Future<void> _choose() async {
    final bytes = await widget.pickPhoto();
    if (!mounted) return;
    if (bytes != null) {
      setState(() => _photo = bytes);
      widget.onPhoto(bytes);
      widget.usePhoto.value = true;
    } else if (_photo == null) {
      widget.usePhoto.value = false; // nothing chosen: back to colour
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.usePhoto.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 8,
          children: [
            for (final usePhoto in [false, true])
              Expanded(
                child: _Choice(
                  selected: photo == usePhoto,
                  semantics: usePhoto ? 'Photo' : 'Colour',
                  onTap: () {
                    setState(() => widget.usePhoto.value = usePhoto);
                    if (usePhoto && _photo == null) _choose();
                  },
                  child: (ink) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(usePhoto ? Icons.photo_outlined : Icons.palette_outlined, size: 18, color: ink),
                      const SizedBox(width: 6),
                      Text(usePhoto ? 'Photo' : 'Colour',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (photo) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              if (_photo != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(_photo!, width: 64, height: 64, fit: BoxFit.cover),
                ),
              if (_photo != null) const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _choose,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(_photo == null ? 'Choose photo…' : 'Choose another…'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.inkText,
                    side: BorderSide(color: AppTheme.divider),
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Tap an area of your drawing to fill it with the photo.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
        ],
      ],
    );
  }
}

/// Advanced pen options: smoothing (steadier lines) and symmetry.
class PenOptions extends StatefulWidget {
  final double smoothing;
  final SymmetryMode symmetry;
  final void Function(double smoothing, SymmetryMode symmetry) onChanged;

  const PenOptions({super.key, required this.smoothing, required this.symmetry, required this.onChanged});

  @override
  State<PenOptions> createState() => _PenOptionsState();
}

class _PenOptionsState extends State<PenOptions> {
  late double _smoothing = widget.smoothing;
  late SymmetryMode _symmetry = widget.symmetry;

  void _set({double? smoothing, SymmetryMode? symmetry}) {
    setState(() {
      _smoothing = smoothing ?? _smoothing;
      _symmetry = symmetry ?? _symmetry;
    });
    widget.onChanged(_smoothing, _symmetry);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Smoothing', _smoothing == 0 ? 'Off' : '${(_smoothing * 100).round()}%'),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 6,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
          ),
          child: Slider(
            padding: const EdgeInsets.symmetric(vertical: 8),
            value: _smoothing,
            activeColor: AppTheme.primary,
            inactiveColor: AppTheme.divider,
            onChanged: (v) => _set(smoothing: v),
          ),
        ),
        const SizedBox(height: 8),
        _label('Symmetry'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in SymmetryMode.values)
              SizedBox(
                width: 92,
                height: 40,
                child: _Choice(
                  selected: _symmetry == m,
                  semantics: 'Symmetry ${m.displayName}',
                  padding: EdgeInsets.zero,
                  onTap: () => _set(symmetry: m),
                  child: (ink) => Text(m.displayName,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ink)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
