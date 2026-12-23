// Inner Beasties' check-in: feeling to face (kept while scribbling),
// felt-tip scribbles placed by the child (nothing placed, coloured or named
// for them), the feeling asked only once, then drawing it.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/kids/kids_voice.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/kids/beastie.dart';
import 'package:mindart_flutter/kids/checkin_screen.dart';
import 'package:mindart_flutter/kids/body_marks.dart';
import 'package:mindart_flutter/kids/feeling_beastie.dart';
import 'package:mindart_flutter/kids/kids_draw.dart';
import 'package:mindart_flutter/kids/kids_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';


void main() {
  // every line said has its spoken clip (tool/kids_lines.py lists them)
  final said = <String>{};
  setUpAll(() => KidsVoice.debugSaid = said.add);
  tearDownAll(() {
    KidsVoice.debugSaid = null;
    final listed = (jsonDecode(File(KidsVoice.listAsset).readAsStringSync()) as Map).keys.toSet();
    final missing = said.where((l) => !listed.contains(l.trim())).toList();
    expect(missing, isEmpty, reason: 'lines with no clip: re-run tool/kids_lines.py and gen_tts_audio.py kids');
    expect(said, isNotEmpty);
  });

  tearDown(() => Flavor.debugOverride = null);

  test('the kids flavour is its own app', () {
    Flavor.debugOverride = AppFlavor.kids;
    expect((Flavor.isKids, Flavor.isInnerLands, Flavor.aiEnhance), (true, false, false));
    expect(Flavor.appName, 'Inner Beasties');
    Flavor.debugOverride = AppFlavor.mindart;
    expect(Flavor.isKids, isFalse);
  });

  testWidgets('feeling first, a beastie arrives to be it, coloured on the child body, then drawn and held up', (tester) async {
    Flavor.debugOverride = AppFlavor.kids;
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    const grit = Beastie('grit', 'Grit', Color(0xFF2E2B3A), Size(800, 1040));
    const sly = Beastie('sly', 'Sly', Color(0xFF3F8C7A), Size(800, 1040), mouth: Offset(400, 300));
    final img = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 60, 40), Paint()..color = const Color(0xFF8FD3A7));
      return rec.endRecording().toImage(60, 40);
    }))!;
    await tester.pumpWidget(MaterialApp(home: CheckInScreen(cast: const [grit, sly], draw: (_) async => img)));
    await tester.pump();
    await settleFonts(tester);
    Future<void> pump(int tenths) async {
      for (var i = 0; i < tenths; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // no becoming: straight to the feeling, asked of the child; no beastie yet
    expect(find.text('How are you feeling right now?'), findsOneWidget);
    expect(find.byType(FeelingBeastie), findsNothing);
    expect(find.textContaining('Grit'), findsNothing, reason: 'beasties have no names');
    expect(find.bySemanticsLabel('Pen'), findsNothing);
    await tester.tap(find.text('worried'));
    await pump(8);
    // a beastie arrives to be the feeling, wearing it
    expect(find.text('Here is your worried feeling.'), findsOneWidget);
    final arrived = tester.widget<FeelingBeastie>(find.byType(FeelingBeastie));
    expect(arrived.feeling, Feeling.worried);
    // it can be swapped for another (none belongs to a feeling)
    await tester.tap(find.byKey(const ValueKey('swap-beastie')));
    await tester.pump();
    expect(tester.widget<FeelingBeastie>(find.byType(FeelingBeastie)).beastie, isNot(arrived.beastie));
    await pump(28);
    // colouring on the child's own body
    expect(find.text('Where do you feel it in your body? Colour there.'), findsOneWidget);
    expect(find.bySemanticsLabel('Pen'), findsNWidgets(8));
    GestureDetector rubOut() => tester.widget<GestureDetector>(find.byKey(const ValueKey('rub-out')));
    expect(rubOut().onTap, isNull, reason: 'nothing placed for the child');
    List<BodyMark> marks() => tester.widget<BodyMapCanvas>(find.byType(BodyMapCanvas)).marks;
    final body = tester.getRect(find.byType(BodyMapCanvas));
    // a felt-tip line
    await tester.dragFrom(body.center, const Offset(30, 20));
    await tester.pump();
    expect(marks().single.kind, MarkKind.line);
    // a finger resting still: a stain that grows stronger
    final rest = await tester.startGesture(body.center + const Offset(0, -60));
    await pump(10);
    final small = marks().last.radius;
    await pump(15);
    expect(marks().last.kind, MarkKind.stain);
    expect(marks().last.radius, greaterThan(small));
    await rest.up();
    // everywhere, and not in my body
    await tester.tap(find.byKey(const ValueKey('everywhere')));
    await tester.tap(find.byKey(const ValueKey('not-in-body')));
    await tester.pump();
    expect(marks().map((m) => m.kind).toList(), [MarkKind.line, MarkKind.stain, MarkKind.everywhere, MarkKind.outside]);
    expect(rubOut().onTap, isNotNull);
    await tester.tap(find.byKey(const ValueKey('rub-out')));
    await tester.pump();
    expect(marks().length, 3);
    // a new pen chosen is remembered for next time
    await tester.tap(find.bySemanticsLabel('Pen').at(3));
    await tester.pump(const Duration(milliseconds: 400));
    expect((await SharedPreferences.getInstance()).getInt('kids_pen'), kidsPens[3].toARGB32());
    // drawn: the beastie holds it up (no feeding), kept
    await tester.tap(find.text('Draw it'));
    await pump(10);
    expect(find.byKey(const ValueKey('held-drawing')), findsOneWidget);
    expect(find.text('Kept safe in My book.'), findsOneWidget);
    await pump(60);
    // worried isn't one of the tender feelings: no grown-up line
    expect(find.text('Back home'), findsOneWidget);
    expect(find.textContaining('Feed'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await settleFonts(tester);
  });

  test('a page note keeps the body marks; an old one (scribbles on the beastie) still reads', () async {
    SharedPreferences.setMockInitialValues({
      'kids_page_notes': jsonEncode({
        '1': {'beastie': 'grit', 'feeling': 'sad', 'scribbles': [[4294901760, 10, 20, 30, 40]]},
      }),
    });
    await KidsPageNote.save(2, KidsPageNote('sly', Feeling.happy, const [], [
      BodyMark(MarkKind.stain, const Color(0xFF00FF00), [const Offset(300, 400)], 50),
      BodyMark(MarkKind.everywhere, const Color(0xFF0000FF)),
    ]));
    final notes = await KidsPageNote.load();
    expect(notes[1]!.scribbles.single.points, [const Offset(10, 20), const Offset(30, 40)]);
    expect(notes[1]!.body, isEmpty);
    expect(notes[2]!.body.map((m) => m.kind), [MarkKind.stain, MarkKind.everywhere]);
    expect(notes[2]!.body.first.radius, 50);
    expect(notes[2]!.body.first.points.single, const Offset(300, 400));
  });

  testWidgets("My book's corner: a page's body marks show in colour at thumbnail size", (tester) async {
    Flavor.debugOverride = AppFlavor.kids;
    const sly = Beastie('sly', 'Sly', Color(0xFF3F8C7A), Size(800, 1040), mouth: Offset(400, 300));
    final key = GlobalKey();
    const green = Color(0xFF3DDC84);
    final note = KidsPageNote('sly', Feeling.happy, const [], [
      BodyMark(MarkKind.stain, green, [const Offset(300, 330)], 30),
      BodyMark(MarkKind.line, const Color(0xFFFF4D4D), [const Offset(270, 420), const Offset(330, 430)]),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: RepaintBoundary(
          key: key,
          child: const SizedBox(width: 76, height: 76, child: ColoredBox(color: Colors.white)),
        ),
      ),
    ));
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox(width: 76, height: 76, child: ColoredBox(color: Colors.white, child: NoteCorner(beastie: sly, note: note, still: true))),
        ),
      ),
    ));
    await tester.pump();
    final bytes = (await tester.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    }))!;
    var green_ = 0, red = 0, fill = 0;
    for (var i = 0; i < bytes.lengthInBytes; i += 4) {
      final r = bytes.getUint8(i), g = bytes.getUint8(i + 1), b = bytes.getUint8(i + 2);
      if (g - r > 50 && g > 150) green_++;
      if (r - g > 60 && r > 180) red++;
      if (r == 0xED && g == 0xE8 && b == 0xF5) fill++;
    }
    expect(green_, greaterThan(15), reason: 'the stain shows');
    expect(red, greaterThan(6), reason: 'the line shows');
    expect(fill, greaterThan(100), reason: 'a faint fill: the body does not vanish on white');
    await tester.pumpWidget(const SizedBox());
    await settleFonts(tester);
  });
}
