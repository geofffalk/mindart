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

  const ShapeOptions({super.key, required this.initial, required this.onChanged});

  @override
  State<ShapeOptions> createState() => _ShapeOptionsState();
}

class _ShapeOptionsState extends State<ShapeOptions> {
  late ShapeToolSettings _s = widget.initial;

  void _set(ShapeToolSettings s) {
    setState(() => _s = s);
    widget.onChanged(s);
  }

  @override
  Widget build(BuildContext context) {
    const perRow = 5;
    final kinds = ShapeKind.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Shape', _s.kind.displayName),
        const SizedBox(height: 8),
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
