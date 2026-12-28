import '../config/flavor.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../widgets/meditation_icon.dart';
import '../config/theme.dart';
import '../services/meditation_service.dart';
import '../models/visual_theme.dart';
import 'meditation_choice_screen.dart';
import 'gallery_screen.dart';
import 'settings_screen.dart';
import 'about_screen.dart';
import 'draw_screen.dart';
import '../services/settings_service.dart';
import '../glasses/glasses.dart';
import '../widgets/glasses_card.dart';

/// Home screen showing list of available meditations
class HomeScreen extends StatefulWidget {
  final int initialTab;
  /// Show the Explore tile: Inner Lands only (null), or forced (tests).
  final bool? showExplore;
  /// Every meditation in one scrolling list rather than tiles: Inner Lands
  /// (null), or forced (tests).
  final bool? inlineList;
  const HomeScreen({super.key, this.initialTab = 0, this.showExplore, this.inlineList});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SettingsService _settingsService = SettingsService();
  late int _selectedIndex = widget.initialTab;
  late AppVisualTheme _visualTheme;

  @override
  void initState() {
    super.initState();
    _visualTheme = _settingsService.getTheme();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // load the backgrounds for both orientations now, so turning the phone
    // shows the new one straight away
    for (final name in Look.glass ? const <String>[] : ['paper_texture', 'neon_backdrop']) {
      for (final suffix in ['', '_landscape']) {
        precacheImage(AssetImage('assets/images/$name$suffix.png'), context);
      }
    }
  }

  void _refreshTheme() {
    setState(() {
      _visualTheme = _settingsService.getTheme();
    });
  }

  @override
  Widget build(BuildContext context) {
    // If we're on settings screen, we should refresh the theme in case it was changed
    final isDark = _visualTheme == AppVisualTheme.blueNeon;
    
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    // Inner Lands: Meditate · Draw · Journal · Settings. Mind Art, as in its
    // earlier builds: Meditate · Journal · About · Settings (no free drawing).
    // (The numbers name the screens: 0 Meditate, 1 Draw, 2 Journal,
    // 3 Settings, 4 About.)
    final tabs = Flavor.isInnerLands
        ? const [
            (0, Icons.self_improvement, 'Meditate'),
            (1, Icons.brush_outlined, 'Draw'),
            (2, Icons.auto_stories_outlined, 'Journal'),
            (3, Icons.settings_outlined, 'Settings'),
          ]
        : const [
            (0, Icons.self_improvement, 'Meditate'),
            (2, Icons.auto_stories_outlined, 'Journal'),
            (4, Icons.info_outline, 'About'),
            (3, Icons.settings_outlined, 'Settings'),
          ];
    Widget tab(int i, IconData icon, String label) => _NavItem(
          icon: icon,
          label: label,
          selected: _selectedIndex == i,
          selectedColor: isDark ? AppTheme.calmBlue : AppTheme.getPrimaryColor(_visualTheme),
          color: isDark ? Colors.white.withValues(alpha: 0.78) : AppTheme.inkTextMuted,
          onTap: () => setState(() {
            _selectedIndex = i;
            // Always refresh theme when navigating
            _visualTheme = _settingsService.getTheme();
          }),
        );
    BoxDecoration barDecoration(Offset shadow) => BoxDecoration(
          color: AppTheme.getSurfaceColor(_visualTheme),
          boxShadow: [
            BoxShadow(
              color: isDark ? AppTheme.inkTextMuted : Colors.black12,
              blurRadius: 10,
              offset: shadow,
            ),
          ],
        );

    final content = Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: AppTheme.getBackgroundGradient(_visualTheme),
        image: AppTheme.paperTextureFor(context),
      ),
      child: SafeArea(
        left: !landscape, // the rail already keeps clear of the left edge
        child: _buildBody(),
      ),
    );

    if (landscape) {
      // Landscape: the tabs in a narrow strip down the left (the standard
      // navigation rail), so screens keep their full height. As wide as the
      // widest label at the reader's text size, so labels never wrap.
      var widest = 0.0;
      for (final (_, _, label) in tabs) {
        final tp = TextPainter(
          text: TextSpan(text: label, style: _NavItem.labelStyle(selected: true)),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        if (tp.width > widest) widest = tp.width;
      }
      final railW = math.max(72.0, widest + 24);
      return Scaffold(
        body: Row(
          children: [
            Container(
              decoration: barDecoration(const Offset(2, 0)),
              child: SafeArea(
                right: false,
                child: SizedBox(
                  width: railW,
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (i, icon, label) in tabs)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: tab(i, icon, label),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      body: content,
      bottomNavigationBar: Container(
        decoration: barDecoration(const Offset(0, -2)),
        // Own bar (not BottomNavigationBar) so a two-line label stays centred
        // and every icon stays on one line.
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, icon, label) in tabs) Expanded(child: tab(i, icon, label)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_selectedIndex) {
      case 0:
        return _buildMeditationList();
      case 1:
        return const DrawScreen();
      case 2:
        return GalleryScreen(visualTheme: _visualTheme);
      case 3:
        return SettingsScreen(onThemeChanged: _refreshTheme);
      case 4:
        return const AboutScreen(); // (Mind Art's own tab)
      default:
        return _buildMeditationList();
    }
  }

  /// Whether "Find out more" (to the About page) shows under Meditate.
  static const _aboutLinkShown = false;

  /// "Based on Transformative Mindfulness Methods." and, beneath it, the
  /// "Find out more" link to About Mind Art (switched off).
  Widget _aboutLine(BuildContext context) {
    // Inner Lands has no about section (user): nothing here
    if (Flavor.isInnerLands) return const SizedBox.shrink();
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextSoft);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // two set lines, shrinking rather than breaking a word (a narrow
        // landscape column with larger text)
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Based on Transformative\nMindfulness Methods.',
              textAlign: TextAlign.center, softWrap: false, style: style),
        ),
        // Neither app links to About from here now: Mind Art has its About
        // tab, and Inner Lands doesn't name Dekyi-Lee (the About page is
        // about her). (Kept, switched off.)
        if (_aboutLinkShown)
        Semantics(
          link: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => openAbout(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text('Find out more',
                  style: style?.copyWith(
                    color: AppTheme.isNeon ? AppTheme.primary : AppTheme.inkText,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  )),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMeditationList() {
    // every meditation, in its group, from the index; a group may be for
    // one app only (Explore: Inner Lands)
    final index = MeditationService.loaded;
    if (index == null) return const SizedBox.shrink();
    final app = (widget.showExplore ?? Flavor.isInnerLands) ? 'innerlands' : 'mindart';
    final groups = <(String tile, String title, MeditationIcon icon, List<(String?, MeditationInfo)> options)>[
      for (final g in index.groups)
        if (g.shownIn(app) && g.options.isNotEmpty && !g.needsGlasses) (g.tile, g.title, _icons[g.icon] ?? _fallbackIcon, g.options),
    ];
    // Inner Lands: every meditation in one scrolling list (no tiles)
    if (widget.inlineList ?? Flavor.isInnerLands) {
      final glasses = Glasses.instance;
      final led = [
        for (final g in index.groups)
          if (g.shownIn(app) && g.needsGlasses) for (final (_, info) in g.options) info,
      ];
      if (glasses == null || led.isEmpty) return _inlineList(groups);
      return ListenableBuilder(
        listenable: glasses,
        builder: (context, _) => _inlineList(groups, withGlasses: glasses.present ? led : const []),
      );
    }
    final tiles = <(String, MeditationIcon, VoidCallback)>[
      for (final (tile, title, icon, options) in groups) (tile, icon, () => _openChoice(title, icon, options)),
    ];
    final wide = tiles.length > 4; // the Explore tile, across the width
    final wideShare = wide ? _wideTileShare : 0.0;

    // One label size for all four tiles: the size at which the widest label
    // line fits its tile, so no tile's text is smaller than the others.
    TextStyle labelStyle(double labelWidth) {
      final base = Theme.of(context).textTheme.titleMedium!.copyWith(
            fontWeight: FontWeight.w600,
            color: AppTheme.inkText,
            height: 1.2,
          );
      final scaler = MediaQuery.textScalerOf(context);
      var widest = 0.0;
      for (final (label, _, _) in tiles) {
        for (final line in label.split('\n')) {
          final tp = TextPainter(
            text: TextSpan(text: line, style: base),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
          )..layout();
          widest = math.max(widest, tp.width);
        }
      }
      final inner = labelWidth;
      final scale = widest > inner ? inner / widest : 1.0;
      return base.copyWith(fontSize: base.fontSize! * scale);
    }

    Widget tileGrid({double aspect = 1.0}) => LayoutBuilder(builder: (context, box) {
          // Recomputed on every layout (so on rotation). The label gets the
          // tile's full width; on short tiles (landscape) the icon shrinks
          // to leave room for it, rather than the whole tile shrinking.
          final tileW = (box.maxWidth - 16) / 2;
          final tileH = tileW / aspect;
          final style = labelStyle(tileW - 2 * 16 - 4); // padding and border
          final twoLines = MediaQuery.textScalerOf(context).scale(style.fontSize!) * 1.2 * 2;
          final iconSize = (tileH - 2 * 16 - 4 - twoLines - 14).clamp(28.0, 44.0);
          // tall enough for the label at the shared size (never shrunk)
          final line = MediaQuery.textScalerOf(context).scale(style.fontSize!) * 1.2;
          final wideH = math.max(tileH * _wideTileShare, line + 2 * 10 + 4);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: aspect,
                children: [
                  for (final (i, (label, icon, onTap)) in tiles.take(4).indexed)
                    _MeditationTile(
                        label: label, icon: icon, onTap: onTap, neonColour: _neonTile[i], labelStyle: style,
                        iconSize: iconSize),
                ],
              ),
              // the fifth, across the width: icon and label in a row
              if (wide) ...[
                const SizedBox(height: 16),
                SizedBox(
                  height: wideH,
                  width: double.infinity,
                  child: _MeditationTile(
                      label: tiles[4].$1, icon: tiles[4].$2, onTap: tiles[4].$3, neonColour: _neonTile[4],
                      labelStyle: style, iconSize: math.min(28, line * 1.15), wide: true),
                ),
              ],
            ],
          );
        });

    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth > constraints.maxHeight) {
        // landscape: title on the left, the four tiles on the right
        const pad = 20.0, gap = 16.0;
        // tiles get most of the width, the title column at least 180
        final gridW = math.min(constraints.maxWidth * 0.65 - pad, constraints.maxWidth - 3 * pad - 180);
        final gridH = constraints.maxHeight - 2 * pad;
        final tileW = (gridW - gap) / 2, tileH = (gridH - (wide ? 2 : 1) * gap) / (2 + wideShare);
        return Padding(
          padding: const EdgeInsets.all(pad),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(Flavor.isInnerLands ? 'assets/images/innerlands/logo.png' : 'assets/images/logo.png', height: constraints.maxHeight < 420 ? 48 : 72),
                      const SizedBox(height: 10),
                      Text(
                        Flavor.appName,
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.inkText,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Guided meditation with creative expression',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.inkTextSoft),
                      ),
                      const SizedBox(height: 18),
                      _aboutLine(context),
                      // (Mind Art only: Inner Lands doesn't name her)
                      if (!Flavor.isInnerLands) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Copyright © Dekyi-Lee Oldershaw 2026',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextMuted),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: pad),
              SizedBox(
                width: gridW,
                child: Center(
                  child: tileGrid(aspect: (tileW / tileH).clamp(0.8, 2.6)),
                ),
              ),
            ],
          ),
        );
      }
      // portrait: everything fits without scrolling; on short screens the
      // logo and gaps shrink and the tiles take the height left over
      final h = constraints.maxHeight;
      final short = h < 700;
      Widget header() => Column(children: [
            Image.asset(Flavor.isInnerLands ? 'assets/images/innerlands/logo.png' : 'assets/images/logo.png', height: short ? (h * 0.11).clamp(48.0, 96.0) : 96),
            SizedBox(height: short ? 6 : 12),
            Text(
              Flavor.appName,
              style: (short
                      ? Theme.of(context).textTheme.displaySmall
                      : Theme.of(context).textTheme.displayMedium)
                  ?.copyWith(fontWeight: FontWeight.bold, color: AppTheme.inkText),
            ),
            const SizedBox(height: 4),
            Text(
              'Guided meditation with creative expression',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.inkTextSoft),
            ),
          ]);
      final copyright = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _aboutLine(context),
          // (Mind Art only: Inner Lands doesn't name her)
          if (!Flavor.isInnerLands) ...[
            const SizedBox(height: 6),
            Text(
              'Copyright © Dekyi-Lee Oldershaw 2026',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextMuted),
            ),
          ],
        ]);
      if (h < 480) {
        // tiny: scroll
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Column(children: [header(), const SizedBox(height: 16), tileGrid(), const SizedBox(height: 16), copyright]),
        );
      }
      return Padding(
        padding: EdgeInsets.fromLTRB(24, short ? 16 : 28, 24, short ? 12 : 24),
        child: Column(
          children: [
            header(),
            SizedBox(height: short ? 16 : 32),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                // square tiles when there's room, otherwise wider than tall
                final tileW = (box.maxWidth - 16) / 2;
                final tileH = math.min(tileW, (box.maxHeight - (wide ? 32 : 16)) / (2 + wideShare));
                return Align(
                  alignment: Alignment.topCenter,
                  child: tileGrid(aspect: tileW / math.max(1, tileH)),
                );
              }),
            ),
            SizedBox(height: short ? 8 : 16),
            copyright,
          ],
        ),
      );
    });
  }

  /// Inner Lands' Meditate screen: the logo and title, then every
  /// meditation as a card in a grid (two across on a phone, three or four on
  /// wider screens), in the index's group order, with no headings (in
  /// landscape, the title on the left and the grid beside it).
  /// While the BreathSense glasses are here, their own section comes first.
  Widget _inlineList(List<(String, String, MeditationIcon, List<(String?, MeditationInfo)>)> groups,
      {List<MeditationInfo> withGlasses = const []}) {
    final others = [for (final g in groups) for (final (_, info) in g.$4) info];
    final scaler = MediaQuery.textScalerOf(context);

    List<Widget> sections(double listWidth) {
      const gap = 12.0;
      final base = Theme.of(context).textTheme.titleMedium!.copyWith(
            fontWeight: FontWeight.w600,
            color: AppTheme.inkText,
            height: 1.2,
          );
      // One title size for every card: the largest at which every title fits
      // in two lines (three with larger text) and no word is wider than the
      // card (never broken).
      final lines = scaler.scale(10) > 11 ? 3 : 2;
      bool fits(double fs, double room) {
        final style = base.copyWith(fontSize: fs);
        for (final m in [...withGlasses, ...others]) {
          for (final word in m.title.split(RegExp(r'\s+'))) {
            final w = TextPainter(text: TextSpan(text: word, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
              ..layout();
            final wide = w.width > room;
            w.dispose();
            if (wide) return false;
          }
          final t = TextPainter(
              text: TextSpan(text: m.title, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: lines)
            ..layout(maxWidth: room);
          final over = t.didExceedMaxLines;
          t.dispose();
          if (over) return false;
        }
        return true;
      }

      // two across on a phone, three or four on wider screens; fewer if the
      // titles couldn't fit (very narrow, very large text)
      var columns = listWidth >= 900 ? 4 : (listWidth >= 560 ? 3 : 2);
      late double cardWidth, size;
      while (true) {
        cardWidth = (listWidth - gap * (columns - 1)) / columns;
        // (less the glowing edge, and a little to spare)
        final room = cardWidth - MeditationGridCard.padding.horizontal - 6;
        size = base.fontSize!;
        while (size > 11 && !fits(size, room)) {
          size -= 0.5;
        }
        if (fits(size, room) || columns == 1) break;
        columns--;
      }
      final titleStyle = base.copyWith(fontSize: size);
      // tall enough for the icon, two lines of title and the length
      final iconSize = (cardWidth * 0.2).clamp(28.0, 40.0);
      final lineH = scaler.scale(size) * 1.2;
      final small = scaler.scale(Theme.of(context).textTheme.bodySmall?.fontSize ?? 12) * 1.4;
      final cardHeight = MeditationGridCard.padding.vertical + iconSize + 14 + lineH * lines + 4 + small + 4;
      Widget grid(List<MeditationInfo> rows) => GridView.count(
            crossAxisCount: columns,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
            childAspectRatio: cardWidth / cardHeight,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final info in rows)
                MeditationGridCard(info: info, titleStyle: titleStyle, iconSize: iconSize, titleLines: lines),
            ],
          );
      Widget heading(String text) => Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Semantics(
              header: true,
              child: Text(text,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w600, color: AppTheme.inkText)),
            ),
          );
      return [
        const SizedBox(height: 12),
        if (withGlasses.isNotEmpty) ...[
          heading('With your glasses'),
          const GlassesCard(),
          const SizedBox(height: gap),
          grid(withGlasses),
          const SizedBox(height: 20),
          heading('All meditations'),
        ],
        grid(others),
      ];
    }

    Widget header({double logo = 88}) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(Flavor.isInnerLands ? 'assets/images/innerlands/logo.png' : 'assets/images/logo.png',
                height: logo),
            const SizedBox(height: 10),
            Text(Flavor.appName,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .displaySmall
                    ?.copyWith(fontWeight: FontWeight.bold, color: AppTheme.inkText)),
            const SizedBox(height: 4),
            Text('Guided meditation with creative expression',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.inkTextSoft)),
          ],
        );
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth > box.maxHeight) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: Row(
            children: [
              Expanded(child: Center(child: SingleChildScrollView(child: header(logo: 64)))),
              const SizedBox(width: 24),
              Expanded(
                flex: 2,
                child: LayoutBuilder(
                  builder: (context, col) => ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: sections(col.maxWidth),
                  ),
                ),
              ),
            ],
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        children: [header(), const SizedBox(height: 8), ...sections(box.maxWidth - 48)],
      );
    });
  }

  /// The icons a group in the index can name.
  static final _icons = <String, MeditationIcon>{
    'bodyScan': iconOf(Icons.accessibility_new_outlined),
    'transformation': iconOf(Icons.change_circle_outlined),
    'quickScan': quickScanIcon,
    'situational': iconOf(Icons.psychology_outlined),
    'explore': iconOf(Icons.spa_outlined),
    'envision': iconOf(Icons.wb_twilight_outlined),
  };
  static final _fallbackIcon = iconOf(Icons.self_improvement_outlined);

  static const _neonTile = [
    Color(0xFF5CE8F7), // cyan
    Color(0xFFFF4FD8), // magenta
    Color(0xFF9D7BFF), // violet
    Color(0xFF7CFFB2), // mint
    Color(0xFFFFC857), // amber (Explore)
  ];

  /// The wide fifth tile's height, as a share of a square tile's.
  static const _wideTileShare = 0.45;

  void _openChoice(String title, MeditationIcon icon, List<(String?, MeditationInfo)> options) {
    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => MeditationChoiceScreen(title: title, icon: icon, options: options),
        ))
        .then((_) => _refreshTheme());
  }
}


/// A calm, simple tile on the home screen: an icon and a name.
class _MeditationTile extends StatelessWidget {
  final String label;
  final MeditationIcon icon;
  final VoidCallback onTap;
  final Color neonColour;
  /// Shared by all tiles, so every label is the same size.
  final TextStyle labelStyle;
  /// Smaller on short tiles (landscape), leaving the label its size.
  final double iconSize;
  /// Across the width (the fifth tile): icon and label side by side.
  final bool wide;
  const _MeditationTile(
      {required this.label,
      required this.icon,
      required this.onTap,
      required this.neonColour,
      required this.labelStyle,
      this.iconSize = 44,
      this.wide = false});

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final glyph = icon(iconSize, AppTheme.isNeon ? neonColour : AppTheme.inkText);
    final twoLines = scaler.scale(labelStyle.fontSize!) * 1.2 * 2;
    Widget text(TextAlign align) => Text(
          label,
          textAlign: align,
          maxLines: 2,
          softWrap: false,
          style: labelStyle,
        );
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: AppTheme.isNeon
                ? Border.all(color: neonColour.withValues(alpha: 0.75), width: 1.5)
                : Border.all(color: AppTheme.inkText.withValues(alpha: 0.16)),
            boxShadow: AppTheme.isNeon
                ? [BoxShadow(color: neonColour.withValues(alpha: 0.35), blurRadius: 18, spreadRadius: 1)]
                : null,
          ),
          padding: wide ? const EdgeInsets.symmetric(horizontal: 16, vertical: 10) : const EdgeInsets.all(16),
          // shrinks to fit shorter tiles (landscape)
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: wide
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    glyph,
                    const SizedBox(width: 14),
                    Text(label, maxLines: 1, softWrap: false, style: labelStyle),
                  ])
                : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                glyph,
                SizedBox(height: iconSize < 44 ? 8 : 14),
                // room for two lines in every tile, so all tiles have the
                // same contents and shrink alike; icons and first lines line
                // up across tiles
                SizedBox(height: twoLines, child: text(TextAlign.center)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// One tab of the bottom bar: icon with a centred label (up to two lines).
class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final Color color;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.color,
    required this.onTap,
  });

  static TextStyle labelStyle({required bool selected}) => TextStyle(
        fontSize: 12.5,
        height: 1.15,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
      );

  @override
  Widget build(BuildContext context) {
    final c = selected ? selectedColor : color;
    return Semantics(
      button: true,
      selected: selected,
      label: label.replaceAll('\n', ' '),
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 40,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: c, size: 26),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: labelStyle(selected: selected).copyWith(color: c),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
