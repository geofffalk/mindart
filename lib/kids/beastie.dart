import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'beastie_arms.dart';
import 'beastie_parts.dart';

/// Inner Beasties: one beastie's art (tool/beasties/gen_beasties.py): a
/// seamless silhouette and a face layer per expression. The body is drawn in
/// [colour]; the face's lids, pupils and teeth are holes the body shows
/// through, so fading the face leaves a clean, empty silhouette.
class Beastie {
  final String id, name;
  final Color colour;
  final Size size;
  /// Where its mouth opens (image pixels): drawings are fed in here.
  final Offset mouth;
  /// How wide and tall its mouth opens (image pixels).
  final Size mouthSize;
  /// A beastie the child built (null: one of the cast).
  final BeastieRecipe? recipe;

  /// Its arms (drawn by the app, held as the feeling is), and how
  /// they're held before any feeling.
  final List<BeastieArm> arms;
  final ArmsPose rest;
  /// Bobbles in its hair (the art's frame, 400 x 520): where, how big.
  final List<(Offset, double)> bobbles;

  const Beastie(this.id, this.name, this.colour, this.size,
      {this.mouth = Offset.zero, this.mouthSize = const Size(128, 104), this.recipe, this.arms = const [], this.rest = ArmsPose.ease, this.bobbles = const []});

  /// One the child made: its body is drawn by the app (BeastieParts) and
  /// kept in [BeastieImages] under [bodyAsset]; its faces are its shape's.
  Beastie.made(BeastieRecipe r, BodyShape shape)
      : this(r.id, '', _midTone(Color(r.colour)), Size(BodyShape.frame.width * 2, BodyShape.frame.height * 2),
            mouth: shape.mouth[r.eyes] ?? shape.mouth[2]!, mouthSize: shape.mouthSize[r.eyes] ?? const Size(128, 104), recipe: r,
            arms: BeastieParts.arms(r, shape), rest: BeastieParts.rest(r), bobbles: BeastieParts.bobbles(r, shape));

  /// Very dark ones (made before the mid-tones) are lifted: a dark mouth
  /// must never disappear into its body.
  static Color _midTone(Color c) {
    final h = HSLColor.fromColor(c);
    return h.lightness < 0.36 ? h.withLightness(0.4).toColor() : c;
  }

  String get _faces => recipe == null ? 'assets/kids/beasties/$id' : 'assets/kids/maker/${recipe!.body}_${recipe!.eyes}';
  String get bodyAsset => recipe == null ? 'assets/kids/beasties/${id}_body.png' : 'made:${recipe!.shapeKey}';
  String faceAsset(Feeling f) => '${_faces}_${f.name}.png';
  /// Before any feeling is chosen: open eyes, no mouth (says nothing).
  String get neutralAsset => '${_faces}_neutral.png';
  /// Mouth wide open, eyes up: being fed a drawing to keep safe.
  String get openAsset => '${_faces}_open.png';
  /// A face without its mouth (the app draws the mouth opening).
  String eyesAsset(String face) => '${_faces}_${face}_eyes.png';

  /// Makes a built beastie ready to show (draws its body, once).
  static Future<Beastie?> prepare(BeastieRecipe r) async {
    final shape = (await BodyShape.load())[r.body];
    if (shape == null) return null;
    final b = Beastie.made(r, shape);
    if (BeastieImages.get(b.bodyAsset) == null) BeastieImages.put(b.bodyAsset, await BeastieParts.render(r, shape, arms: false));
    return b;
  }

  static const _madeKey = 'kids_made';

  /// The beasties the child built, oldest first.
  static Future<List<BeastieRecipe>> madeRecipes() async {
    final raw = (await SharedPreferences.getInstance()).getString(_madeKey);
    if (raw == null) return [];
    try {
      return [for (final j in jsonDecode(raw) as List) BeastieRecipe.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }

  /// Keeps [r] (replacing one with its id), or with [remove], forgets it.
  static Future<void> keepMade(BeastieRecipe r, {bool remove = false}) async {
    final list = [for (final m in await madeRecipes()) if (m.id != r.id) m];
    if (!remove) list.add(r);
    await (await SharedPreferences.getInstance()).setString(_madeKey, jsonEncode([for (final m in list) m.toJson()]));
  }

  /// The beasties the child built, ready to show.
  static Future<List<Beastie>> loadMade() async {
    final out = <Beastie>[];
    for (final r in await madeRecipes()) {
      final b = await prepare(r);
      if (b != null) out.add(b);
    }
    return out;
  }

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
            mouth: switch (b['mouth']) {
              [final num x, final num y] => Offset(x.toDouble(), y.toDouble()),
              _ => Offset((b['width'] as num) / 2, (b['height'] as num) * 0.25),
            },
            mouthSize: switch (b['mouthSize']) {
              [final num w, final num h] => Size(w.toDouble(), h.toDouble()),
              _ => const Size(128, 104),
            },
            bobbles: [
              for (final o in (b['bobbles'] as List?) ?? const [])
                (Offset((o[0] as num).toDouble(), (o[1] as num).toDouble()), (o[2] as num).toDouble()),
            ],
            arms: [for (final a in (b['arms'] as List?) ?? const []) BeastieArm.fromJson(a as Map<String, dynamic>)],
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
/// In the order they're offered: two rows of four.
enum Feeling { happy, excited, calm, sad, lonely, worried, cross, scared }

/// Decoded images, kept for the session.
class BeastieImages {
  static final _cache = <String, ui.Image>{};
  static ui.Image? get(String asset) => _cache[asset];

  static final _bounds = <String, ui.Rect>{};

  /// The beastie itself within its picture (which has room all round), as
  /// shares of it: to tuck it right into a corner.
  static Future<ui.Rect?> bounds(String bodyAsset) async {
    final done = _bounds[bodyAsset];
    if (done != null) return done;
    final body = await load(bodyAsset);
    final data = await body?.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (body == null || data == null) return null;
    final px = data.buffer.asUint8List();
    final w = body.width, h = body.height;
    var l = w, t = h, r = -1, b = -1;
    for (var y = 0; y < h; y += 2) {
      for (var x = 0; x < w; x += 2) {
        if (px[(y * w + x) * 4 + 3] <= 128) continue;
        if (x < l) l = x;
        if (x > r) r = x;
        if (y < t) t = y;
        if (y > b) b = y;
      }
    }
    if (r < 0) return null;
    return _bounds[bodyAsset] = ui.Rect.fromLTRB(l / w, t / h, (r + 2) / w, (b + 2) / h);
  }

  static ui.Rect? boundsNow(String bodyAsset) => _bounds[bodyAsset];

  static final _feet = <String, (double, double, double)>{};

  /// Where the body stands (from its silhouette, once): the height of its
  /// lowest point and the left and right of what is near the ground, as
  /// shares of the image; for the shadow under its feet.
  static Future<(double, double, double)?> feet(String bodyAsset) async {
    final done = _feet[bodyAsset];
    if (done != null) return done;
    final body = await load(bodyAsset);
    if (body == null) return null;
    final data = await body.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final px = data.buffer.asUint8List();
    final w = body.width, h = body.height;
    bool solid(int x, int y) => px[(y * w + x) * 4 + 3] > 128;
    for (var y = h - 1; y > 0; y--) {
      if (!List.generate(w, (x) => solid(x, y)).any((v) => v)) continue;
      // the band just above the lowest point
      var left = w, right = -1;
      for (var yy = y; yy > y - h ~/ 30 && yy > 0; yy--) {
        for (var x = 0; x < w; x++) {
          if (solid(x, yy)) {
            if (x < left) left = x;
            if (x > right) right = x;
          }
        }
      }
      return _feet[bodyAsset] = (y / h, left / w, right / w);
    }
    return null;
  }

  static (double, double, double)? feetNow(String bodyAsset) => _feet[bodyAsset];
  static void put(String key, ui.Image image) => _cache[key] = image;
  static final _loading = <String, Future<ui.Image?>>{};

  /// (One decode each, however many ask for it at once.)
  static Future<ui.Image?> load(String asset) {
    final done = _cache[asset];
    if (done != null) return Future.value(done);
    return _loading[asset] ??= _decode(asset).whenComplete(() {
      // (a block: returning the removed future would wait for itself)
      _loading.remove(asset);
    });
  }

  static Future<ui.Image?> _decode(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      return _cache[asset] = (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }
}
