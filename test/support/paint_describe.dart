// Describes the drawing screen in text for the characterisation tests
// (test/paint_screen_steps_test.dart): its words, buttons, icons and the
// look of its chrome (colours, corner radii, sizes), in tree order.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';
import 'package:mindart_flutter/widgets/puffy.dart';

String _c(Color? c) => c == null ? '-' : '#${c.toARGB32().toRadixString(16)}';
String _n(double? d) => d == null ? '-' : (d == d.roundToDouble() ? d.toInt().toString() : d.toStringAsFixed(1));

String _radius(BorderRadiusGeometry? r) {
  if (r is BorderRadius) return 'r${_n(r.topLeft.x)}';
  return r == null ? '' : 'r?';
}

String _shape(ShapeBorder? s) => switch (s) {
      null => '',
      RoundedRectangleBorder b => _radius(b.borderRadius),
      CircleBorder _ => 'circle',
      StadiumBorder _ => 'stadium',
      _ => s.runtimeType.toString(),
    };

/// One line per widget that says something about the screen.
String describePaint(WidgetTester tester) {
  final out = <String>[];
  // the canvas's own drawing is left out (it isn't what's tested here)
  final canvas = find.byType(PaintCanvas);
  final insideCanvas = canvas.evaluate().isEmpty
      ? <Element>{}
      : find.descendant(of: canvas, matching: find.byWidgetPredicate((_) => true)).evaluate().toSet();
  for (final e in find.byWidgetPredicate((_) => true).evaluate()) {
    if (insideCanvas.contains(e)) continue;
    final w = e.widget;
    final key = w.key is ValueKey<String> ? ' key=${(w.key as ValueKey<String>).value}' : '';
    switch (w) {
      case Text t when t.data != null:
        out.add('text "${t.data!.replaceAll('\n', ' ')}" ${_c(t.style?.color)} ${_n(t.style?.fontSize)}$key');
      case Icon i when i.icon != null:
        out.add('icon ${i.icon!.codePoint.toRadixString(16)} ${_c(i.color)} ${_n(i.size)}$key');
      case Tooltip t:
        out.add('tooltip "${t.message}"$key');
      case Semantics s when s.properties.label != null && s.properties.label!.isNotEmpty:
        out.add('label "${s.properties.label}"${s.properties.selected == true ? ' selected' : ''}$key');
      case Puffy p:
        out.add('puffy ${_c(p.colour)} r${_n(p.radius)} d${_n(p.depth)}$key');
      case PuffyButton p:
        out.add('puffyButton ${_c(p.colour)} r${_n(p.radius)}${p.selected ? ' selected' : ''}$key');
      case AppBar a:
        out.add('appBar ${_c(a.backgroundColor)} h${_n(a.toolbarHeight)} lead${_n(a.leadingWidth)}$key');
      case Scaffold s:
        out.add('scaffold ${_c(s.backgroundColor)} resize=${s.resizeToAvoidBottomInset}$key');
      case Material m when m.color != null || m.shape != null || m.borderRadius != null:
        out.add('material ${_c(m.color)} ${_shape(m.shape)}${_radius(m.borderRadius)} e${_n(m.elevation)}$key');
      case Container c when c.decoration is BoxDecoration:
        final d = c.decoration! as BoxDecoration;
        out.add('box ${_c(d.color)} ${_radius(d.borderRadius)}${d.shape == BoxShape.circle ? 'circle' : ''}$key');
      case DecoratedBox b when b.decoration is BoxDecoration:
        final d = b.decoration as BoxDecoration;
        out.add('decorated ${_c(d.color)} ${_radius(d.borderRadius)}$key');
      default:
        if (key.isNotEmpty) out.add('keyed ${w.runtimeType}$key');
    }
  }
  return out.join('\n');
}
