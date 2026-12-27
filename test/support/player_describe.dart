// Describes what the meditation player shows, in text, for the
// characterisation tests (test/player_steps_test.dart): the words, the stage
// widgets present and every setting each figure widget was given.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/widgets/feelings_mandala.dart';
import 'package:mindart_flutter/widgets/glass_figure.dart';
import 'package:mindart_flutter/widgets/horizon_scene.dart';
import 'package:mindart_flutter/widgets/paper_figure.dart';
import 'package:mindart_flutter/widgets/path_animation.dart';
import 'package:mindart_flutter/widgets/side_drawings.dart';

/// The widgets that tell one way of showing a step from another.
const stageTypes = [
  'GlassFigure', 'PaperFigure', 'HorizonScene', 'FeelingsMandala', 'SideDrawings',
  'ConstellationFigure', 'MistOrb', 'BreathingSphere', 'GlassBubble', 'BreathFlow', 'PathAnimation',
  'LocatingAnimation', 'OpeningAnimation', 'HandScanAnimation', 'PageView', 'SpaceBackdrop',
  'WatercolourBloom', 'WatercolourRelease', 'StepProgressBar', 'FadeTransition',
  '_BreathingCircle', '_SlowPulsingCircle', '_FadingCircle', '_GlassArrival',
  '_FeelingsPainter', '_BlueCirclePainter', '_OutsideBody', 'Image', 'ShaderMask',
];

String v(Object? o) => switch (o) {
      null => '-',
      Color c => '#${c.toARGB32().toRadixString(16)}',
      double d => d.toStringAsFixed(3),
      Function _ => 'fn',
      List l => '[${l.map(v).join(' ')}]',
      Rect r => 'R(${v(r.left)},${v(r.top)},${v(r.right)},${v(r.bottom)})',
      Size s => 'S(${v(s.width)},${v(s.height)})',
      Offset p => 'O(${v(p.dx)},${v(p.dy)})',
      (double, double) r => '(${v(r.$1)},${v(r.$2)})',
      _ => o.toString(),
    };

// the feelings' marks: how many, and (when there are any) each one's colour
// and the word shown beside it
String _marks(List<GlassMark> marks) =>
    marks.isEmpty ? '0' : '${marks.length} [${marks.map((m) => '${v(m.colour)}${m.label == null ? '' : ' "${m.label}"'}').join(', ')}]';

// (the glass figure turns on a real-time clock, so where an orb lands depends
// on the turn at the moment of the hold: only whether there is one)
String _glass(GlassFigure g) => 'Glass{folder ${g.folder} frames ${g.frames} region ${v(g.region)} '
    'fill ${v(g.fill)} band ${v(g.band)} fadeIn ${g.fadeIn} progress ${v(g.progress)} '
    'progressOf ${v(g.progressOf)} turn ${g.turn.inMilliseconds} mist ${v(g.mistA)}/${v(g.mistB)} '
    'placeSphere ${g.placeSphere} sphereColor ${v(g.sphereColor)} sphereColours ${v(g.sphereColours)} '
    'keepsSphere ${g.keepsSphere} marks ${_marks(g.marks)} onSphere ${v(g.onSphere)} '
    'cyclesColour ${g.cyclesColour} turning ${g.turning} mistOf ${v(g.mistOf)} '
    'sphereVisible ${v(g.sphereVisible)} rootsOf ${v(g.rootsOf)} roots ${v(g.rootsColours)} '
    'tendrils ${v(g.tendrilColours)} orbsOf ${v(g.orbsOf)} breath ${g.breath != null} '
    'sphere ${g.sphere != null} r ${v(g.sphereRadius)} frame ${g.sphereFrame != null} focus ${g.focus} '
    'frameSize ${v(g.frameSize)} drawing ${g.drawing != null} atHeight ${v(g.drawingAtHeight)} '
    'drawingProgressOf ${v(g.drawingProgressOf)} drawingOpacityOf ${v(g.drawingOpacityOf)} '
    'drawingBg ${v(g.drawingBackground)} ground ${g.ground} groundLevel ${v(g.groundLevel)} '
    'groundGlow ${v(g.groundGlow)} sphereLevel ${g.sphereLevel != null} crop ${v(g.crop)}}';

String _paper(PaperFigure p) => 'Paper{who ${p.who} wash ${v(p.washA)}/${v(p.washB)} fill ${v(p.fill)} '
    'band ${v(p.band)} area ${v(p.area)} fadeIn ${p.fadeIn} progressOf ${v(p.progressOf)} '
    'mistOf ${v(p.mistOf)} placeSphere ${p.placeSphere} cyclesColour ${p.cyclesColour} '
    'keepsSphere ${p.keepsSphere} sphereColours ${v(p.sphereColours)} onSphere ${v(p.onSphere)} '
    'sphere ${p.sphere} r ${v(p.sphereRadius)} marks ${_marks(p.marks)} sphereLevel ${p.sphereLevel != null} '
    'sphereVisible ${v(p.sphereVisible)} ground ${p.ground} groundLevel ${v(p.groundLevel)} '
    'breath ${p.breath != null} rootsOf ${v(p.rootsOf)} roots ${v(p.rootsColours)} '
    'tendrils ${v(p.tendrilColours)} roomBelow ${v(p.roomBelow)} drawing ${p.drawing != null} '
    'atHeight ${v(p.drawingAtHeight)} drawingArea ${v(p.drawingArea)} '
    'drawingSecondsOf ${v(p.drawingSecondsOf)} orbsOf ${v(p.orbsOf)}}';

String _horizon(HorizonScene h) => 'Horizon{at ${v(h.horizon)} lights ${h.lights.length} '
    'paths ${h.paths.length} drawings ${h.drawings.length} fresh ${v(h.fresh)} release ${h.release}}';

String _mandala(FeelingsMandala m) => 'Mandala{feelings ${m.feelings.length} placing ${v(m.placing)} '
    'grow ${v(m.growSeconds)}}';

String _side(SideDrawings s) => 'Side{drawings ${s.drawings.length} fresh ${v(s.fresh)} '
    'aspect ${v(s.figureAspect)} bg ${v(s.background)} sheets ${v(s.sheets)}}';

String _path(PathAnimation p) => 'Path{pts ${p.pathPoints.length} progress ${v(p.progress)} '
    'stroke ${v(p.strokeColor)} w ${v(p.strokeWidth)} fill ${p.showFillOnComplete}/${v(p.fillColor)} '
    'dotted ${p.dotted} pencil ${p.pencil} style ${p.animationStyle} viewport ${v(p.viewport)}}';

/// One block describing what the player shows now.
String describeStep(WidgetTester tester) {
  final types = <String>{};
  final details = <String>[];
  for (final e in find.byWidgetPredicate((_) => true).evaluate()) {
    final w = e.widget;
    types.add(w.runtimeType.toString());
    if (w is CustomPaint && w.painter != null) types.add(w.painter.runtimeType.toString());
    if (w is ClipPath && w.clipper != null) types.add(w.clipper.runtimeType.toString());
    switch (w) {
      case GlassFigure g:
        details.add(_glass(g));
      case PaperFigure p:
        details.add(_paper(p));
      case HorizonScene h:
        details.add(_horizon(h));
      case FeelingsMandala m:
        details.add(_mandala(m));
      case SideDrawings s:
        details.add(_side(s));
      case PathAnimation p:
        details.add(_path(p));
    }
  }
  final shown = [for (final t in stageTypes) if (types.contains(t)) t];
  final texts = [
    for (final t in tester.widgetList<Text>(find.byType(Text)))
      if (t.data != null && !RegExp(r'^\d\d:\d\d$').hasMatch(t.data!)) t.data!.replaceAll('\n', ' '),
  ];
  final icons = [
    for (final i in tester.widgetList<Icon>(find.byType(Icon)))
      if (i.icon != null) iconName(i.icon!),
  ];
  return [
    '  words: ${texts.join(' | ')}',
    '  shows: ${shown.join(',')}',
    '  icons: ${icons.join(',')}',
    for (final d in details) '  $d',
  ].join('\n');
}

String iconName(IconData i) => switch (i) {
      Icons.skip_next => 'next',
      Icons.skip_previous => 'prev',
      Icons.play_arrow => 'play',
      Icons.pause => 'pause',
      Icons.close => 'close',
      Icons.brush => 'brush',
      _ => 'icon${i.codePoint.toRadixString(16)}',
    };
