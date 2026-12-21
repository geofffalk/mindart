import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';


import '../config/flavor.dart';
import 'puffy.dart';
import '../config/theme.dart';
import 'hsl_color_picker.dart' show panelConstraints;

/// Basic drawing: a grid of colours across the whole spectrum (no colour
/// picker): neutrals first, then each hue bright, light and dark. Six to a row.
const List<(Color, String)> kBasicColours = [
  (Color(0xFF000000), 'Black'),
  (Color(0xFF424242), 'Dark grey'),
  (Color(0xFF9E9E9E), 'Grey'),
  (Color(0xFFE0E0E0), 'Light grey'),
  (Color(0xFFFFFFFF), 'White'),
  (Color(0xFF6D4C41), 'Brown'),
  (Color(0xFFE53935), 'Red'),
  (Color(0xFFFB8C00), 'Orange'),
  (Color(0xFFFDD835), 'Yellow'),
  (Color(0xFF43A047), 'Green'),
  (Color(0xFF1E88E5), 'Blue'),
  (Color(0xFF8E24AA), 'Purple'),
  (Color(0xFFD81B60), 'Pink'),
  (Color(0xFFFFB300), 'Amber'),
  (Color(0xFF7CB342), 'Lime'),
  (Color(0xFF00897B), 'Teal'),
  (Color(0xFF039BE5), 'Sky'),
  (Color(0xFF3949AB), 'Indigo'),
  (Color(0xFFEF9A9A), 'Light red'),
  (Color(0xFFFFCC80), 'Light orange'),
  (Color(0xFFFFF59D), 'Light yellow'),
  (Color(0xFFA5D6A7), 'Light green'),
  (Color(0xFF90CAF9), 'Light blue'),
  (Color(0xFFCE93D8), 'Light purple'),
  (Color(0xFFF48FB1), 'Light pink'),
  (Color(0xFFFFE082), 'Light amber'),
  (Color(0xFFC5E1A5), 'Light lime'),
  (Color(0xFF80CBC4), 'Light teal'),
  (Color(0xFF81D4FA), 'Light sky'),
  (Color(0xFF9FA8DA), 'Light indigo'),
  (Color(0xFFB71C1C), 'Dark red'),
  (Color(0xFFE65100), 'Dark orange'),
  (Color(0xFFF9A825), 'Dark yellow'),
  (Color(0xFF1B5E20), 'Dark green'),
  (Color(0xFF0D47A1), 'Dark blue'),
  (Color(0xFF4A148C), 'Dark purple'),
  (Color(0xFF880E4F), 'Dark pink'),
  (Color(0xFFFF6F00), 'Dark amber'),
  (Color(0xFF33691E), 'Dark lime'),
  (Color(0xFF004D40), 'Dark teal'),
  (Color(0xFF01579B), 'Dark sky'),
  (Color(0xFF1A237E), 'Dark indigo'),
];

/// Basic drawing: three sizes, thin to thick.
const List<(double, String)> kBasicSizes = [(3, 'Thin'), (8, 'Medium'), (18, 'Thick')];

/// The Basic drawing panel: a grid of colours and three sizes. Returns the
/// chosen colour and size, also when it's closed without Done (swiped away
/// or tapped outside: user).
Future<(Color, double)?> showBasicColourSheet(
  BuildContext context, {
  required Color colour,
  required double size,
}) async {
  var c = colour, s = size;
  final kids = Flavor.isKids; // (Inner Beasties: puffy paints)
  final head = kids
      ? GoogleFonts.outfit(color: const Color(0xFF2A2433), fontSize: 20, fontWeight: FontWeight.w700)
      : TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.w600, fontSize: 16);
  final done = await showModalBottomSheet<(Color, double)>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    constraints: panelConstraints(context),
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 20),
          decoration: BoxDecoration(
              color: kids ? const Color(0xFFF5F9FD) : AppTheme.surface, borderRadius: BorderRadius.circular(kids ? 32 : 20)),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Colour', style: head),
                    ),
                    if (kids)
                      PuffyButton(
                        colour: const Color(0xFFFF6B4A),
                        radius: 20,
                        depth: 5,
                        label: 'Done',
                        onTap: () => Navigator.of(context).pop((c, s)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          child: Text('Done', style: GoogleFonts.outfit(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                        ),
                      )
                    else
                    TextButton(
                      onPressed: () => Navigator.of(context).pop((c, s)),
                      child: Text('Done', style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GridView.count(
                    crossAxisCount: 6,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    children: [
                      for (final (colour, name) in kBasicColours)
                        Semantics(
                          button: true,
                          selected: colour == c,
                          label: name,
                          child: GestureDetector(
                            onTap: () => setState(() => c = colour),
                            child: kids
                                ? Puffy(
                                    colour: colour,
                                    radius: 16,
                                    depth: 5,
                                    press: colour == c ? 1 : 0,
                                    child: SizedBox.expand(
                                      child: colour == c
                                          ? Icon(Icons.check_rounded,
                                              color: colour.computeLuminance() > 0.5 ? const Color(0xFF2A2433) : Colors.white)
                                          : null,
                                    ),
                                  )
                                : Container(
                              decoration: BoxDecoration(
                                color: colour,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: colour == c ? AppTheme.inkText : AppTheme.inkText.withValues(alpha: 0.15),
                                  width: colour == c ? 3 : 1,
                                ),
                              ),
                              child: colour == c
                                  ? Icon(Icons.check,
                                      color: colour.computeLuminance() > 0.5 ? AppTheme.inkText : Colors.white)
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text('Size', style: head),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final (size, name) in kBasicSizes)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: size == s,
                          label: name,
                          child: GestureDetector(
                            onTap: () => setState(() => s = size),
                            child: Container(
                              height: 56,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                color: kids ? Colors.white : null,
                                borderRadius: BorderRadius.circular(kids ? 20 : 14),
                                border: Border.all(
                                  color: size == s ? AppTheme.inkText : AppTheme.inkText.withValues(alpha: 0.15),
                                  width: size == s ? 2.5 : 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              // the dot is the size it draws (and the colour)
                              child: Container(
                                width: size + 4,
                                height: size + 4,
                                decoration: BoxDecoration(
                                  color: c,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppTheme.inkText.withValues(alpha: 0.3)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return done ?? (c, s);
}
