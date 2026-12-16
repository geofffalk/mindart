import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config/theme.dart';
import '../models/canvas_items.dart';
import '../widgets/space_backdrop.dart';
import 'story_plan.dart';
import 'story_replay.dart';

/// The decoded pictures (and the logo) a story is painted from.
class StoryAssets {
  final Map<StoryClip, ui.Image> pictures;
  final ui.Image? logo;
  final Map<StoryClip, Replay> replays;
  StoryAssets(this.pictures, this.logo, [this.replays = const {}]);

  static Future<StoryAssets> load(StoryPlan plan) async {
    await SpaceBackdrop.load();
    final pictures = <StoryClip, ui.Image>{};
    for (final c in plan.clips) {
      final png = c.picture;
      if (png == null) continue;
      final codec = await ui.instantiateImageCodec(png);
      pictures[c] = (await codec.getNextFrame()).image;
    }
    ui.Image? logo;
    try {
      final data = await rootBundle.load('assets/images/innerlands/logo.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 256);
      logo = (await codec.getNextFrame()).image;
    } catch (_) {}
    await warmFonts();
    final replays = <StoryClip, Replay>{
      for (final c in plan.clips)
        if (c.rounds case final r? when r.isNotEmpty) c: Replay(r),
    };
    return StoryAssets(pictures, logo, replays);
  }

  /// The bundled fonts load on first use: a video's first frames mustn't
  /// be painted in a stand-in font.
  static Future<void> warmFonts() async {
    for (final f in TextFont.values) {
      f.style(size: 12, color: Colors.white);
      f.style(size: 12, color: Colors.white, bold: true);
    }
    try {
      await GoogleFonts.pendingFonts();
    } catch (_) {}
  }
}

double _ease(double x) {
  final t = x.clamp(0.0, 1.0);
  return t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
}

double _easeOut(double x) => 1 - math.pow(1 - x.clamp(0.0, 1.0), 3).toDouble();

/// Paints the story at [t] seconds into [size]. The editor's preview and
/// the exported video both use this, so what you see is what you share.
/// Everything follows from [t] (no clock), so frames can be painted in any
/// order.
void paintStory(Canvas canvas, Size size, StoryPlan plan, StoryAssets assets, double t) {
  final clips = plan.shown;
  final rect = Offset.zero & size;
  canvas.save();
  canvas.clipRect(rect);
  _paintBackground(canvas, size, plan, t);
  if (clips.isEmpty) {
    canvas.restore();
    return;
  }
  final (starts, total) = plan.timeline;
  t = t.clamp(0.0, math.max(0.0, total - 1e-3));
  var i = 0;
  for (var k = 0; k < clips.length; k++) {
    if (starts[k] <= t) i = k;
  }
  final clip = clips[i];
  final local = t - starts[i];
  final arriving = i > 0 && clip.transitionSeconds > 0 && local < clip.transitionSeconds;
  if (!arriving) {
    _paintClip(canvas, size, plan, assets, clip, local);
  } else {
    final prev = clips[i - 1];
    final p = local / clip.transitionSeconds;
    _paintTransition(canvas, size, plan, assets, prev, t - starts[i - 1], clip, local, p);
  }
  // a soft bell glow isn't needed: the music carries the ending
  canvas.restore();
}

void _paintBackground(Canvas canvas, Size size, StoryPlan plan, double t) {
  final rect = Offset.zero & size;
  switch (plan.background) {
    case StoryBackground.space:
    case StoryBackground.blur: // under the blurred picture, at the edges
      // faster than the app's own drift (1/20 of the time), so it shows
      SpaceBackdrop.paintScene(canvas, size, 400 + t * 20);
    case StoryBackground.horizon:
      SpaceBackdrop.paintScene(canvas, size, 400 + t * 20, landscape: true);
    case StoryBackground.night:
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1B1636), Color(0xFF0B1426), Color(0xFF05070D)],
          ).createShader(rect),
      );
      // a slow glow that breathes
      final c = Offset(size.width * (0.5 + 0.08 * math.sin(t * 0.3)), size.height * 0.42);
      canvas.drawCircle(
        c,
        size.width * 0.9,
        Paint()
          ..shader = ui.Gradient.radial(c, size.width * 0.9, [
            const Color(0xFF6C4BD8).withValues(alpha: 0.22 + 0.05 * math.sin(t * 0.8)),
            const Color(0x00000000),
          ]),
      );
    case StoryBackground.sheet:
      canvas.drawRect(rect, Paint()..color = AppTheme.sheet);
  }
}

/// The safe area, top and bottom (fractions of the height). In a 9:16 story
/// the platforms' own bars, buttons, name and caption cover the top ~12%
/// and the bottom ~20%, so pictures and words stay between.
(double, double) _safe(StoryFormat f) => switch (f) {
      StoryFormat.story => (0.12, 0.79),
      StoryFormat.post => (0.06, 0.94),
      StoryFormat.square => (0.06, 0.94),
    };

/// Where a clip's picture sits, leaving room for its words.
Rect _pictureBox(Size size, StoryPlan plan, StoryClip clip) {
  final w = size.width, h = size.height;
  final hasText = clip.text.trim().isNotEmpty;
  final (top, bottom) = _safe(plan.format);
  // room for the words above or below
  final words = hasText && clip.textPlace != TextPlace.middle ? (bottom - top) * 0.24 : 0.0;
  final left = w * 0.07, right = w * 0.93;
  if (clip.textPlace == TextPlace.top) return Rect.fromLTRB(left, h * (top + words), right, h * bottom);
  return Rect.fromLTRB(left, h * top, right, h * (bottom - words));
}

void _paintClip(Canvas canvas, Size size, StoryPlan plan, StoryAssets assets, StoryClip clip, double local,
    {bool words = true}) {
  if (clip.isCard) {
    _paintCard(canvas, size, plan, assets, clip, local);
    return;
  }
  final image = assets.pictures[clip];
  if (plan.background == StoryBackground.blur && image != null) {
    _paintBlurred(canvas, size, image);
  }
  final replay = assets.replays[clip];
  if (clip.kind == ClipKind.replay && replay != null) {
    final filter = _filterOf(clip.filter);
    if (filter != null) canvas.saveLayer(Offset.zero & size, Paint()..colorFilter = filter);
    replay.paint(canvas, _pictureBox(size, plan, clip), local / clip.seconds, sheet: clip.sheet);
    if (filter != null) canvas.restore();
  } else if (image != null) {
    _paintPicture(canvas, size, plan, clip, image, local);
  }
  if (words) _paintWords(canvas, size, plan, clip, local, _pictureBox(size, plan, clip));
}

void _paintBlurred(Canvas canvas, Size size, ui.Image image) {
  final rect = Offset.zero & size;
  final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
  // cover the frame
  final scale = math.max(size.width / src.width, size.height / src.height) * 1.15;
  final dst = Rect.fromCenter(center: rect.center, width: src.width * scale, height: src.height * scale);
  canvas.saveLayer(rect, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: size.width * 0.05, sigmaY: size.width * 0.05));
  canvas.drawImageRect(image, src, dst, Paint()..filterQuality = FilterQuality.low);
  canvas.restore();
  canvas.drawRect(rect, Paint()..color = const Color(0x8C05070D));
}

void _paintPicture(Canvas canvas, Size size, StoryPlan plan, StoryClip clip, ui.Image image, double local) {
  final box = _pictureBox(size, plan, clip);
  final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
  final fit = math.min(box.width / src.width, box.height / src.height);
  final dst = Rect.fromCenter(center: box.center, width: src.width * fit, height: src.height * fit);
  // the slow movement while it's on show
  final p = (local / clip.seconds).clamp(0.0, 1.0);
  var scale = 1.0;
  var dx = 0.0, dy = 0.0, turn = 0.0;
  switch (clip.motion) {
    case ClipMotion.zoomIn:
      scale = 1 + 0.12 * p;
    case ClipMotion.zoomOut:
      scale = 1.12 - 0.12 * p;
    case ClipMotion.panLeft:
      scale = 1.08;
      dx = size.width * 0.04 * (1 - 2 * p);
    case ClipMotion.panRight:
      scale = 1.08;
      dx = -size.width * 0.04 * (1 - 2 * p);
    case ClipMotion.drift:
      scale = 1.03 + 0.02 * math.sin(local * 0.9);
      dy = size.height * 0.008 * math.sin(local * 1.1);
      turn = 0.012 * math.sin(local * 0.7);
    case ClipMotion.still:
      break;
  }
  canvas.save();
  canvas.translate(dst.center.dx + dx, dst.center.dy + dy);
  canvas.rotate(turn);
  canvas.scale(scale);
  canvas.translate(-dst.center.dx, -dst.center.dy);
  final radius = Radius.circular(size.width * 0.03);
  canvas.clipRRect(RRect.fromRectAndRadius(dst, radius));
  // on the sheet it was made on
  if (clip.sheet != null) canvas.drawRect(dst, Paint()..color = clip.sheet!);
  final paint = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = _filterOf(clip.filter);
  canvas.drawImageRect(image, src, dst, paint);
  switch (clip.filter) {
    case ClipFilter.glow:
      // a bloom: a blurred copy added on top
      canvas.saveLayer(dst.inflate(size.width * 0.05),
          Paint()
            ..blendMode = BlendMode.plus
            ..color = const Color(0x8CFFFFFF)
            ..imageFilter = ui.ImageFilter.blur(sigmaX: size.width * 0.018, sigmaY: size.width * 0.018));
      canvas.drawImageRect(image, src, dst, Paint());
      canvas.restore();
    case ClipFilter.dream:
      canvas.saveLayer(dst.inflate(size.width * 0.05),
          Paint()
            ..blendMode = BlendMode.screen
            ..color = const Color(0x99FFFFFF)
            ..imageFilter = ui.ImageFilter.blur(sigmaX: size.width * 0.03, sigmaY: size.width * 0.03));
      canvas.drawImageRect(image, src, dst, Paint());
      canvas.restore();
    default:
      break;
  }
  canvas.restore();
}

ColorFilter? _filterOf(ClipFilter f) => switch (f) {
      ClipFilter.warm => const ColorFilter.matrix([
          1.08, 0, 0, 0, 12, //
          0, 1.0, 0, 0, 4,
          0, 0, 0.88, 0, -6,
          0, 0, 0, 1, 0,
        ]),
      ClipFilter.cool => const ColorFilter.matrix([
          0.9, 0, 0, 0, -6, //
          0, 1.0, 0, 0, 2,
          0, 0, 1.1, 0, 14,
          0, 0, 0, 1, 0,
        ]),
      ClipFilter.mono => const ColorFilter.matrix([
          0.3, 0.59, 0.11, 0, 0, //
          0.3, 0.59, 0.11, 0, 0,
          0.3, 0.59, 0.11, 0, 0,
          0, 0, 0, 1, 0,
        ]),
      _ => null,
    };

void _paintCard(Canvas canvas, Size size, StoryPlan plan, StoryAssets assets, StoryClip clip, double local) {
  final w = size.width, h = size.height;
  if (plan.background == StoryBackground.blur) {
    // the first picture, blurred, behind the cards too
    final first = assets.pictures.entries.where((e) => e.key.included).firstOrNull?.value;
    if (first != null) _paintBlurred(canvas, size, first);
  }
  // a soft light behind the words
  final c = Offset(w / 2, h * 0.47);
  final glow = (0.6 + 0.4 * _easeOut(local / 1.5));
  canvas.drawCircle(
    c,
    w * 0.7,
    Paint()
      ..shader = ui.Gradient.radial(c, w * 0.7, [
        const Color(0xFF7FE3FF).withValues(alpha: 0.13 * glow),
        const Color(0xFF8A6CFF).withValues(alpha: 0.07 * glow),
        const Color(0x00000000),
      ], [0, 0.45, 1]),
  );
  final (safeTop, safeBottom) = _safe(plan.format);
  final box = Rect.fromLTRB(w * 0.08, h * (safeTop + 0.08), w * 0.92, h * (safeBottom - 0.08));
  // the opening card names the meditation above its words
  if (clip.kind == ClipKind.intro && plan.title.trim().isNotEmpty && plan.title.trim() != clip.text.trim()) {
    final a = _easeOut(local / 1.0);
    final tp = TextPainter(
      text: TextSpan(
        text: plan.title.toUpperCase(),
        style: TextFont.inter.style(size: w * 0.032, color: Colors.white.withValues(alpha: 0.72 * a)).copyWith(letterSpacing: w * 0.006),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: box.width);
    tp.paint(canvas, Offset(w / 2 - tp.width / 2, box.top + box.height * 0.18 - tp.height / 2));
  }
  _paintWords(canvas, size, plan, clip, local, box, big: true);
  if (clip.kind == ClipKind.outro && plan.mark) {
    final a = _easeOut((local - 0.6) / 1.0);
    final logo = assets.logo;
    final s = w * 0.11;
    final y = h * (safeBottom - 0.04);
    final label = TextPainter(
      text: TextSpan(
        text: 'Made with Inner Lands',
        style: TextFont.outfit.style(size: w * 0.034, color: Colors.white.withValues(alpha: 0.85 * a)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rowW = (logo != null ? s + w * 0.025 : 0) + label.width;
    var x = w / 2 - rowW / 2;
    if (logo != null) {
      canvas.drawImageRect(
        logo,
        Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
        Rect.fromLTWH(x, y - s / 2, s, s),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: a),
      );
      x += s + w * 0.025;
    }
    label.paint(canvas, Offset(x, y - label.height / 2));
  }
}

/// The clip's words in [box]'s text zone, coming in as chosen.
void _paintWords(Canvas canvas, Size size, StoryPlan plan, StoryClip clip, double local, Rect box, {bool big = false}) {
  final text = clip.text.trim();
  if (text.isEmpty) return;
  final w = size.width, h = size.height;
  final fontSize = w * (big ? 0.07 : 0.054) * (plan.font == TextFont.caveat ? 1.25 : 1);
  final glowColour = const Color(0xFF7FE3FF);
  final shadows = switch (plan.textLook) {
    TextLook.glow => [
        Shadow(color: glowColour.withValues(alpha: 0.85), blurRadius: fontSize * 0.6),
        Shadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: fontSize * 0.25),
      ],
    TextLook.band => const <Shadow>[],
    TextLook.plain => [Shadow(color: Colors.black.withValues(alpha: 0.7), blurRadius: fontSize * 0.2)],
  };
  TextStyle style(double alpha) => plan.font
      .style(size: fontSize, color: Colors.white.withValues(alpha: alpha))
      .copyWith(height: 1.25, shadows: [for (final s in shadows) Shadow(color: s.color.withValues(alpha: s.color.a * alpha), blurRadius: s.blurRadius)]);

  // how far in: starts a moment after the clip does (sooner in short clips)
  final delay = math.min(0.35, clip.seconds * 0.1);
  final fadeTime = math.min(0.9, clip.seconds * 0.3);
  final since = local - delay;
  InlineSpan span;
  var lift = 0.0;
  var whole = 1.0;
  switch (clip.textAnimation) {
    case TextAnimation.fade:
      whole = _easeOut(since / fadeTime);
      span = TextSpan(text: text, style: style(whole));
    case TextAnimation.rise:
      final a = _easeOut(since / fadeTime);
      whole = a;
      lift = (1 - a) * h * 0.035;
      span = TextSpan(text: text, style: style(a));
    case TextAnimation.type:
      final perChar = math.min(0.05, math.max(0.02, (clip.seconds * 0.5) / math.max(1, text.length)));
      final shown = (since / perChar).floor().clamp(0, text.length);
      // laid out whole, so lines don't jump as letters appear
      span = TextSpan(children: [
        TextSpan(text: text.substring(0, shown), style: style(1)),
        TextSpan(text: text.substring(shown), style: style(0)),
      ]);
    case TextAnimation.words:
      final words = text.split(' ');
      final per = math.min(0.32, math.max(0.12, (clip.seconds * 0.55) / words.length));
      span = TextSpan(children: [
        for (var k = 0; k < words.length; k++)
          TextSpan(text: k == words.length - 1 ? words[k] : '${words[k]} ', style: style(_easeOut((since - k * per) / 0.5))),
      ]);
  }
  final tp = TextPainter(text: span, textAlign: TextAlign.center, textDirection: TextDirection.ltr)
    // narrower in a story: the platforms' buttons run down the right
    ..layout(maxWidth: w * (plan.format == StoryFormat.story ? 0.76 : 0.84));
  final (safeTop, safeBottom) = _safe(plan.format);
  final double y;
  if (big || clip.textPlace == TextPlace.middle) {
    y = box.center.dy - tp.height / 2;
  } else if (clip.textPlace == TextPlace.top) {
    y = math.max(h * safeTop, box.top - tp.height - h * 0.03);
  } else {
    y = math.min(h * safeBottom - tp.height, box.bottom + h * 0.03);
  }
  final at = Offset(w / 2 - tp.width / 2, y + lift);
  if (plan.textLook == TextLook.band) {
    final pad = fontSize * 0.5;
    final a = clip.textAnimation == TextAnimation.fade || clip.textAnimation == TextAnimation.rise
        ? whole
        : _easeOut(since / 0.4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(at.dx - pad, at.dy - pad * 0.6, tp.width + pad * 2, tp.height + pad * 1.2),
        Radius.circular(pad),
      ),
      Paint()..color = const Color(0xFF05070D).withValues(alpha: 0.55 * a),
    );
  }
  tp.paint(canvas, at);
}

void _layer(Canvas canvas, Size size, {double alpha = 1, double blur = 0}) {
  final paint = Paint()..color = Colors.white.withValues(alpha: alpha.clamp(0.0, 1.0));
  if (blur > 0.3) paint.imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
  canvas.saveLayer(Offset.zero & size, paint);
}

void _paintTransition(Canvas canvas, Size size, StoryPlan plan, StoryAssets assets, StoryClip out, double outLocal,
    StoryClip into, double inLocal, double p) {
  final w = size.width, h = size.height;
  final e = _ease(p);
  void paintOut() => _paintClip(canvas, size, plan, assets, out, outLocal);
  void paintIn() => _paintClip(canvas, size, plan, assets, into, inLocal);
  switch (into.transition) {
    case ClipTransition.cut:
      paintIn();
    case ClipTransition.fade:
      _layer(canvas, size, alpha: 1 - e);
      paintOut();
      canvas.restore();
      _layer(canvas, size, alpha: e);
      paintIn();
      canvas.restore();
    case ClipTransition.mist:
      // dissolves into mist, and the next condenses out of it
      _layer(canvas, size, alpha: 1 - e, blur: w * 0.03 * e);
      paintOut();
      canvas.restore();
      _layer(canvas, size, alpha: e, blur: w * 0.03 * (1 - e));
      paintIn();
      canvas.restore();
    case ClipTransition.zoom:
      _layer(canvas, size, alpha: 1 - e);
      canvas.translate(w / 2, h / 2);
      canvas.scale(1 + 0.6 * e);
      canvas.translate(-w / 2, -h / 2);
      paintOut();
      canvas.restore();
      _layer(canvas, size, alpha: e);
      canvas.translate(w / 2, h / 2);
      canvas.scale(0.8 + 0.2 * e);
      canvas.translate(-w / 2, -h / 2);
      paintIn();
      canvas.restore();
    case ClipTransition.slide:
      canvas.save();
      canvas.translate(-w * e, 0);
      paintOut();
      canvas.restore();
      canvas.save();
      canvas.translate(w * (1 - e), 0);
      paintIn();
      canvas.restore();
    case ClipTransition.wipe:
      // the next rises up from below behind a soft edge
      _layer(canvas, size, alpha: 1 - e);
      paintOut();
      canvas.restore();
      canvas.saveLayer(Offset.zero & size, Paint());
      paintIn();
      final edge = h * (1.25 - 1.5 * e);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(Offset(0, edge - h * 0.25), Offset(0, edge),
              [const Color(0x00000000), const Color(0xFF000000)]),
      );
      canvas.restore();
    case ClipTransition.star:
      // the next grows out of a single star, as the glass body arrives
      _layer(canvas, size, alpha: 1 - _easeOut(p * 1.6));
      paintOut();
      canvas.restore();
      final centre = into.isCard ? Offset(w / 2, h * 0.47) : _pictureBox(size, plan, into).center;
      final grow = 0.02 + 0.98 * _easeOut(p);
      _layer(canvas, size, alpha: math.min(1, p * 2.5));
      canvas.translate(centre.dx, centre.dy);
      canvas.scale(grow);
      canvas.translate(-centre.dx, -centre.dy);
      _paintClip(canvas, size, plan, assets, into, inLocal, words: false);
      canvas.restore();
      // the star itself: brightest at the start, fading as it opens
      final shine = math.max(0.0, 1 - p * 1.4);
      if (shine > 0) {
        final r = w * (0.05 + 0.25 * p);
        canvas.drawCircle(
          centre,
          r,
          Paint()
            ..shader = ui.Gradient.radial(centre, r, [
              Colors.white.withValues(alpha: shine),
              const Color(0xFF7FE3FF).withValues(alpha: 0.5 * shine),
              const Color(0x00000000),
            ], [0, 0.25, 1]),
        );
        final spike = Paint()
          ..color = Colors.white.withValues(alpha: 0.7 * shine)
          ..strokeWidth = w * 0.003;
        canvas.drawLine(centre - Offset(r * 1.6, 0), centre + Offset(r * 1.6, 0), spike);
        canvas.drawLine(centre - Offset(0, r * 1.6), centre + Offset(0, r * 1.6), spike);
      }
      if (!into.isCard) _paintWords(canvas, size, plan, into, inLocal, _pictureBox(size, plan, into));
  }
}

/// Paints one frame to an image at [width] x [height].
Future<ui.Image> renderStoryFrame(StoryPlan plan, StoryAssets assets, double t, int width, int height) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  paintStory(canvas, Size(width.toDouble(), height.toDouble()), plan, assets, t);
  final picture = recorder.endRecording();
  return picture.toImage(width, height).whenComplete(picture.dispose);
}

/// When a clip is fully on show (its words in), for a still picture.
double settledTime(StoryPlan plan, StoryClip clip) {
  final list = plan.shown;
  final i = list.indexOf(clip);
  if (i < 0) return 0;
  final start = plan.timeline.$1[i];
  return start + math.min(clip.seconds * 0.85, math.max(clip.transitionSeconds + 0.2, clip.seconds - 0.3));
}
