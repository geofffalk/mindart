import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// Inner Beasties: one beastie's art (tool/beasties/gen_beasties.py): a
/// seamless silhouette and a face layer per expression. The body is drawn in
/// [colour]; the face's lids, pupils and teeth are holes the body shows
/// through, so fading the face leaves a clean, empty silhouette.
class Beastie {
  final String id, name;
  final Color colour;
  final Size size;
  const Beastie(this.id, this.name, this.colour, this.size);

  String get bodyAsset => 'assets/kids/beasties/${id}_body.png';
  String faceAsset(Feeling f) => 'assets/kids/beasties/${id}_${f.name}.png';
  /// Before any feeling is chosen: open eyes, no mouth (says nothing).
  String get neutralAsset => 'assets/kids/beasties/${id}_neutral.png';

  static List<Beastie> all = const [];

  /// Loads the cast (once). Missing in other flavours and in tests: none.
  static Future<List<Beastie>> load() async {
    if (all.isNotEmpty) return all;
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/kids/beasties/beasties.json')) as Map<String, dynamic>;
      all = [
        for (final b in j['beasties'] as List)
          Beastie(
            b['id'] as String,
            b['name'] as String,
            Color(int.parse((b['colour'] as String).substring(1), radix: 16) | 0xFF000000),
            Size((b['width'] as num).toDouble(), (b['height'] as num).toDouble()),
          ),
      ];
    } catch (_) {
      all = const [];
    }
    return all;
  }
}

/// The feelings a beastie can show. Words only: no colour is tied to a
/// feeling (the child chooses any colours themselves).
enum Feeling { happy, calm, sad, worried, cross, scared }

/// Decoded images, kept for the session.
class BeastieImages {
  static final _cache = <String, ui.Image>{};
  static ui.Image? get(String asset) => _cache[asset];
  static Future<ui.Image?> load(String asset) async {
    final done = _cache[asset];
    if (done != null) return done;
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      return _cache[asset] = (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }
}
