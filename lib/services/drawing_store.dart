import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../models/brush_settings.dart';
import '../models/canvas_items.dart';
import '../models/paper.dart';
import '../widgets/paint_canvas.dart';

/// Keeps free drawings (the Draw tab) editable: each drawing's strokes,
/// fills, text and shapes are saved in its own folder, so it can be reopened
/// and carried on later. Meditation drawings are never stored this way: they
/// can only be edited while their meditation is open.
///
/// A folder holds doc.json (strokes, items, order, frame), one PNG per fill
/// and per photo inside a shape, and optionally voice notes (note_0.aac,
/// note_1.aac...; older ones saved a single audio.aac) and a preview
/// (preview.png).
class DrawingStore {
  /// The folder all drawings live in; the app's documents folder by default.
  final Future<Directory> Function() _base;

  DrawingStore({Future<Directory> Function()? base})
      : _base = base ?? (() async => Directory('${(await getApplicationDocumentsDirectory()).path}/drawings'));

  /// The draft: a free drawing left unfinished.
  static const draft = 'draft';

  /// The folder name of a saved free drawing.
  static String nameFor(int sessionTime) => 'drawing_$sessionTime';

  Future<Directory> _dir(String name) async => Directory('${(await _base()).path}/$name');

  Future<bool> exists(String name) async => File('${(await _dir(name)).path}/doc.json').exists();

  Future<void> delete(String name) async {
    final dir = await _dir(name);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// Saves [snap] (replacing anything saved under [name] before).
  Future<void> save(String name, CanvasSnapshot snap,
      {List<Uint8List> voiceNotes = const [], Uint8List? preview}) async {
    final dir = await _dir(name);
    // write to a fresh folder, then swap it in: a failed save never leaves
    // a half-written drawing behind
    final tmp = Directory('${dir.path}.saving');
    if (await tmp.exists()) await tmp.delete(recursive: true);
    await tmp.create(recursive: true);

    Future<String> png(ui.Image image, String file) async {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      await File('${tmp.path}/$file').writeAsBytes(bytes);
      return file;
    }

    final fills = <Map<String, Object?>>[];
    for (var i = 0; i < snap.fills.length; i++) {
      final f = snap.fills[i];
      if (f.isEmpty) {
        fills.add({'empty': true, 'layer': f.layer}); // removed by the lasso
        continue;
      }
      fills.add({
        'file': await png(f.image, 'fill_$i.png'),
        'rect': _rect(f.rect),
        'layer': f.layer,
        if (f.mask) 'mask': true,
        if (f.cut != null) 'cut': await png(f.cut!, 'fill_${i}_cut.png'), // a smudge
      });
    }
    final items = <Object?>[];
    for (var i = 0; i < snap.items.length; i++) {
      final item = snap.items[i];
      switch (item) {
        case null:
          items.add(null);
        case TextItem t:
          items.add({
            'type': 'text',
            'text': t.text,
            'origin': _offset(t.origin),
            'size': t.fontSize,
            'color': t.color.toARGB32(),
            'opacity': t.opacity,
            'font': t.font.name,
            'bold': t.bold,
            'italic': t.italic,
            'layer': t.layer,
            if (t.mask) 'mask': true,
          });
        case ShapeItem sh:
          items.add({
            'type': 'shape',
            'kind': sh.kind.name,
            'a': _offset(sh.a),
            'b': _offset(sh.b),
            'color': sh.color.toARGB32(),
            'opacity': sh.opacity,
            'filled': sh.filled,
            'width': sh.strokeWidth,
            'fillColor': sh.fillColor?.toARGB32(),
            'fillPhoto': sh.fillPhoto == null ? null : await png(sh.fillPhoto!, 'photo_$i.png'),
            'fillOpacity': sh.fillOpacity,
            'layer': sh.layer,
            if (sh.mask) 'mask': true,
            if (sh.skewX != 0) 'skewX': sh.skewX,
            if (sh.skewY != 0) 'skewY': sh.skewY,
          });
      }
    }
    final doc = {
      'version': 1,
      'world': [snap.worldSize.width, snap.worldSize.height],
      'history': snap.history,
      'paths': [
        for (final p in snap.paths)
          {
            'points': [for (final q in p.points) ...[q.dx, q.dy]],
            'times': p.times,
            'pressures': p.pressures,
            'style': p.settings.style.name,
            'color': p.settings.color.toARGB32(),
            'size': p.settings.size,
            'opacity': p.settings.opacity,
            'nib': p.settings.nib.name,
            if (p.symmetry != SymmetryMode.off) 'symmetry': p.symmetry.name,
            if (p.symmetry != SymmetryMode.off) 'centre': _offset(p.centre),
            'layer': p.layer,
            if (p.mask) 'mask': true,
          },
      ],
      'layers': [
        for (final l in snap.layers ?? const [CanvasLayer(id: 0, name: 'Layer 1')])
          {
            'id': l.id,
            'name': l.name,
            'visible': l.visible,
            'opacity': l.opacity,
            if (l.blend != LayerBlend.normal) 'blend': l.blend.name,
          },
      ],
      'activeLayer': snap.activeLayer,
      'fills': fills,
      'items': items,
      if (snap.base != null) 'base': {'file': 'base.png', 'rect': _rect(snap.base!.rect)},
      if (snap.enhanceOf != null) 'enhanceOf': [snap.enhanceOf!.$1, snap.enhanceOf!.$2],
      if (snap.ground != PaperGround.plain) 'ground': snap.ground.name,
      if (snap.crop case final c?) 'crop': [c.left, c.top, c.right, c.bottom],
    };
    if (snap.base != null) await File('${tmp.path}/base.png').writeAsBytes(snap.base!.png);
    await File('${tmp.path}/doc.json').writeAsString(jsonEncode(doc));
    for (var i = 0; i < voiceNotes.length; i++) {
      await File('${tmp.path}/note_$i.aac').writeAsBytes(voiceNotes[i]);
    }
    if (preview != null) await File('${tmp.path}/preview.png').writeAsBytes(preview);

    if (await dir.exists()) await dir.delete(recursive: true);
    await tmp.rename(dir.path);
  }

  /// The drawing saved under [name], or null if there is none (or it can't
  /// be read).
  Future<CanvasSnapshot?> load(String name) async {
    try {
      final dir = await _dir(name);
      final doc = jsonDecode(await File('${dir.path}/doc.json').readAsString()) as Map<String, dynamic>;

      Future<ui.Image> image(String file) async {
        final codec = await ui.instantiateImageCodec(await File('${dir.path}/$file').readAsBytes());
        return (await codec.getNextFrame()).image;
      }

      final paths = <DrawnPath>[
        for (final p in (doc['paths'] as List).cast<Map<String, dynamic>>())
          DrawnPath(
            points: _offsets((p['points'] as List).cast<num>()),
            times: (p['times'] as List).cast<int>(),
            pressures: (p['pressures'] as List?)?.map((v) => (v as num).toDouble()).toList(),
            complete: true,
            settings: BrushSettings(
              style: BrushStyle.values.byName(p['style'] as String),
              color: Color(p['color'] as int),
              size: (p['size'] as num).toDouble(),
              opacity: (p['opacity'] as num).toDouble(),
              nib: BrushNib.values.byName(p['nib'] as String),
            ),
            symmetry: SymmetryMode.values.asNameMap()[p['symmetry']] ?? SymmetryMode.off,
            centre: p['centre'] == null ? Offset.zero : _toOffset(p['centre'] as List),
            layer: (p['layer'] as int?) ?? 0,
            mask: (p['mask'] as bool?) ?? false,
          ),
      ];
      final fills = <FillOperation>[];
      for (final f in (doc['fills'] as List).cast<Map<String, dynamic>>()) {
        final layer = (f['layer'] as int?) ?? 0;
        if (f['empty'] == true) {
          fills.add(FillOperation(image: await _blank(), rect: Rect.zero, layer: layer));
        } else {
          final cut = f['cut'] as String?;
          fills.add(FillOperation(
              image: await image(f['file'] as String),
              rect: _toRect(f['rect'] as List),
              layer: layer,
              mask: (f['mask'] as bool?) ?? false,
              cut: cut == null ? null : await image(cut)));
        }
      }
      final items = <CanvasItem?>[];
      for (final raw in doc['items'] as List) {
        if (raw == null) {
          items.add(null);
          continue;
        }
        final m = raw as Map<String, dynamic>;
        if (m['type'] == 'text') {
          items.add(TextItem(
            text: m['text'] as String,
            origin: _toOffset(m['origin'] as List),
            fontSize: (m['size'] as num).toDouble(),
            color: Color(m['color'] as int),
            opacity: (m['opacity'] as num).toDouble(),
            font: TextFont.values.byName(m['font'] as String),
            bold: m['bold'] as bool,
            italic: m['italic'] as bool,
            layer: (m['layer'] as int?) ?? 0,
            mask: (m['mask'] as bool?) ?? false,
          ));
        } else {
          final photo = m['fillPhoto'] as String?;
          final fillColor = m['fillColor'] as int?;
          items.add(ShapeItem(
            kind: ShapeKind.values.byName(m['kind'] as String),
            a: _toOffset(m['a'] as List),
            b: _toOffset(m['b'] as List),
            color: Color(m['color'] as int),
            opacity: (m['opacity'] as num).toDouble(),
            filled: m['filled'] as bool,
            strokeWidth: (m['width'] as num).toDouble(),
            fillColor: fillColor == null ? null : Color(fillColor),
            fillPhoto: photo == null ? null : await image(photo),
            fillOpacity: (m['fillOpacity'] as num).toDouble(),
            layer: (m['layer'] as int?) ?? 0,
            mask: (m['mask'] as bool?) ?? false,
            skewX: (m['skewX'] as num?)?.toDouble() ?? 0,
            skewY: (m['skewY'] as num?)?.toDouble() ?? 0,
          ));
        }
      }
      final world = (doc['world'] as List).cast<num>();
      final baseDoc = doc['base'] as Map<String, dynamic>?;
      final base = baseDoc == null
          ? null
          : await BaseImage.decode(await File('${dir.path}/${baseDoc['file']}').readAsBytes(), _toRect(baseDoc['rect'] as List));
      final link = doc['enhanceOf'] as List?;
      return CanvasSnapshot(
        base: base,
        enhanceOf: link == null ? null : (link[0] as int, link[1] as int),
        ground: PaperGround.values.asNameMap()[doc['ground']] ?? PaperGround.plain,
        crop: switch (doc['crop']) {
          [final num l, final num t, final num r, final num b] =>
            Rect.fromLTRB(l.toDouble(), t.toDouble(), r.toDouble(), b.toDouble()),
          _ => null,
        },
        paths: paths,
        fills: fills,
        history: (doc['history'] as List).cast<String>(),
        worldSize: Size(world[0].toDouble(), world[1].toDouble()),
        items: items,
        layers: doc['layers'] == null
            ? null
            : [
                for (final l in (doc['layers'] as List).cast<Map<String, dynamic>>())
                  CanvasLayer(
                    id: l['id'] as int,
                    name: l['name'] as String,
                    visible: l['visible'] as bool,
                    opacity: (l['opacity'] as num).toDouble(),
                    blend: LayerBlend.values.asNameMap()[l['blend']] ?? LayerBlend.normal,
                  ),
              ],
        activeLayer: (doc['activeLayer'] as int?) ?? 0,
      );
    } catch (e) {
      debugPrint('Could not open drawing $name: $e');
      return null;
    }
  }

  /// A 1 x 1 transparent image (a removed fill keeps its place).
  static Future<ui.Image> _blank() {
    final rec = ui.PictureRecorder();
    Canvas(rec);
    return rec.endRecording().toImage(1, 1);
  }

  Future<Uint8List?> _file(String name, String file) async {
    final f = File('${(await _dir(name)).path}/$file');
    return await f.exists() ? f.readAsBytes() : null;
  }

  /// The voice notes kept with [name], in order.
  Future<List<Uint8List>> voiceNotes(String name) async {
    final notes = <Uint8List>[];
    for (var i = 0;; i++) {
      final note = await _file(name, 'note_$i.aac');
      if (note == null) break;
      notes.add(note);
    }
    if (notes.isEmpty) {
      final old = await _file(name, 'audio.aac'); // saved before several notes
      if (old != null) notes.add(old);
    }
    return notes;
  }
  Future<Uint8List?> preview(String name) => _file(name, 'preview.png');

  static List<double> _offset(Offset o) => [o.dx, o.dy];
  static Offset _toOffset(List v) => Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());
  static List<double> _rect(Rect r) => [r.left, r.top, r.right, r.bottom];
  static Rect _toRect(List v) => Rect.fromLTRB(
      (v[0] as num).toDouble(), (v[1] as num).toDouble(), (v[2] as num).toDouble(), (v[3] as num).toDouble());
  static List<Offset> _offsets(List<num> flat) => [
        for (var i = 0; i + 1 < flat.length; i += 2) Offset(flat[i].toDouble(), flat[i + 1].toDouble()),
      ];
}
