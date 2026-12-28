import '../utils/body_path_geometry.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../models/look.dart';
import '../models/meditation.dart';

/// One meditation in the index (assets/meditations/index.json).
class MeditationInfo {
  /// Stored with saved sessions: never reused or renumbered.
  final int id;
  final String title;
  /// What the Journal calls a session of it (e.g. "Quick Scan").
  final String name;
  final String description;
  final String assetPath;
  /// Its icon on Inner Lands' Meditate grid (a name in meditation_icons.dart).
  final String? icon;

  const MeditationInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.assetPath,
    String? name,
    this.icon,
  }) : name = name ?? title;
}

/// A group on the Meditate screen: a tile (Mind Art) or a heading (Inner
/// Lands), with the meditations it offers.
class MeditationGroup {
  final String title;
  /// The tile's label (may break onto two lines); the title if not given.
  final String tile;
  /// A name from the app's icon set (see home_screen's _icons).
  final String icon;
  /// The apps showing it (mindart, innerlands); empty = both.
  final List<String> apps;
  /// Part of Inner Lands Plus (index "plus": true).
  final bool plus;
  /// Each option's label (null: shown by its length) and meditation.
  final List<(String?, MeditationInfo)> options;
  /// Meditations once offered here, merged into others and no longer offered
  /// (index "merged"); still this group's for Plus (old Journal entries).
  final List<int> merged;
  /// Shown only while the BreathSense glasses are here (index "needs":
  /// "glasses"), in a section of its own.
  final bool needsGlasses;

  const MeditationGroup({
    required this.title,
    required this.tile,
    required this.icon,
    required this.apps,
    required this.options,
    this.plus = false,
    this.merged = const [],
    this.needsGlasses = false,
  });

  bool shownIn(String app) => apps.isEmpty || apps.contains(app);
}

/// The index: every meditation, and how the Meditate screen groups them.
class MeditationIndex {
  final List<MeditationInfo> meditations;
  final List<MeditationGroup> groups;
  const MeditationIndex(this.meditations, this.groups);

  factory MeditationIndex.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final meditations = [
      for (final m in j['meditations'] as List<dynamic>)
        MeditationInfo(
          id: m['id'] as int,
          title: m['title'] as String,
          name: m['name'] as String?,
          icon: m['icon'] as String?,
          description: (m['description'] as String?) ?? '',
          assetPath: 'assets/meditations/${m['file']}',
        ),
    ];
    final byId = {for (final m in meditations) m.id: m};
    final groups = [
      for (final g in j['groups'] as List<dynamic>)
        MeditationGroup(
          title: g['title'] as String,
          tile: (g['tile'] as String?) ?? g['title'] as String,
          icon: (g['icon'] as String?) ?? '',
          apps: [for (final a in (g['apps'] as List<dynamic>?) ?? const []) a as String],
          plus: (g['plus'] as bool?) ?? false,
          needsGlasses: g['needs'] == 'glasses',
          merged: [for (final m in (g['merged'] as List<dynamic>?) ?? const []) m as int],
          options: [
            for (final o in g['options'] as List<dynamic>)
              if (byId[o['meditation']] case final info?) (o['label'] as String?, info),
          ],
        ),
    ];
    return MeditationIndex(meditations, groups);
  }

  /// Whether meditation [id] is part of Inner Lands Plus (in a Plus group).
  bool isPlus(int id) => groups.any((g) => g.plus && (g.options.any((o) => o.$2.id == id) || g.merged.contains(id)));

  MeditationInfo? byId(int id) {
    for (final m in meditations) {
      if (m.id == id) return m;
    }
    return null;
  }
}

/// Service for loading and managing meditations
class MeditationService {
  static const indexAsset = 'assets/meditations/index.json';

  /// The index, once loaded (main() loads it before the app starts).
  static MeditationIndex? loaded;
  static Future<MeditationIndex>? _loading;

  /// Loads the index (once).
  /// Loads the index and the named body areas (once).
  static Future<MeditationIndex> loadIndex() => _loading ??= () async {
        BodyAreas.use(await rootBundle.loadString(BodyAreas.asset));
        return loaded = MeditationIndex.fromJson(await rootBundle.loadString(indexAsset));
      }();

  /// Uses [index] and [areas] (tests: read from the files directly).
  static void useIndex(String index, {String? areas}) {
    if (areas != null) BodyAreas.use(areas);
    loaded = MeditationIndex.fromJson(index);
    _loading = Future.value(loaded);
  }

  /// Every meditation in the index (empty until it's loaded).
  List<MeditationInfo> get availableMeditations => loaded?.meditations ?? const [];

  /// Load a full meditation from assets
  Future<Meditation> loadMeditation(MeditationInfo info) async {
    try {
      final jsonString = await rootBundle.loadString(info.assetPath);
      final jsonData = json.decode(jsonString);
      return Meditation.fromJson(jsonData);
    } on Exception catch (e) {
      print('Error loading meditation ${info.title}: $e');
      rethrow;
    }
  }

  /// Load body path coordinates from CSV asset
  Future<List<Offset>> loadBodyPath(String pathName, String model, Size canvasSize) async {
    try {
      final assetPath = 'assets/body_paths/${model}_$pathName.csv';
      final csvString = await rootBundle.loadString(assetPath);
      final lines = csvString.trim().split('\n');
      
      final coordinates = <Offset>[];
      const maxX = 580.0;
      const maxY = 756.0;
      
      for (final line in lines) {
        final parts = line.split(',');
        if (parts.length >= 2) {
          final x = double.tryParse(parts[0].trim()) ?? 0;
          final y = double.tryParse(parts[1].trim()) ?? 0;
          
          // Scale coordinates to canvas size
          final scaledX = (x / maxX) * canvasSize.width;
          final scaledY = (y / maxY) * canvasSize.height;
          
          coordinates.add(Offset(scaledX, scaledY));
        }
      }
      
      return coordinates;
    } on Exception catch (e) {
      print('Error loading body path $pathName: $e');
      return [];
    }
  }

  /// Load body path as normalized (0-1) coordinates for PathAnimation widget
  /// The path is centered horizontally within the 0-1 space
  Future<List<Offset>> loadNormalizedPath(String pathName, String model) async {
    try {
      final assetPath = 'assets/body_paths/${model}_$pathName.csv';
      final csvString = await rootBundle.loadString(assetPath);
      final lines = csvString.trim().split('\n');
      
      // First pass: collect raw coordinates and find bounds
      final rawCoords = <Offset>[];
      double minX = double.infinity, maxX = double.negativeInfinity;
      double minY = double.infinity, maxY = double.negativeInfinity;
      
      for (final line in lines) {
        if (line.trim().isEmpty) continue;
        final parts = line.split(',');
        if (parts.length >= 2) {
          final x = double.tryParse(parts[0].trim()) ?? 0;
          final y = double.tryParse(parts[1].trim()) ?? 0;
          rawCoords.add(Offset(x, y));
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
      
      if (rawCoords.isEmpty) return [];
      
      // Calculate dimensions and centering offset
      final width = maxX - minX;
      final height = maxY - minY;
      
      // Second pass: normalize and center
      final coordinates = <Offset>[];
      for (final coord in rawCoords) {
        // Normalize relative to actual bounds, then center
        final normalizedX = (coord.dx - minX) / width;
        final normalizedY = (coord.dy - minY) / height;
        coordinates.add(Offset(normalizedX, normalizedY));
      }
      
      return coordinates;
    } on Exception catch (e) {
      print('Error loading normalized path $pathName: $e');
      return [];
    }
  }

  /// Load body path with raw absolute coordinates
  /// No scaling or transformation - preserves exact spatial relationships
  Future<List<Offset>> loadAbsolutePath(String pathName, String model) async {
    try {
      final assetPath = 'assets/body_paths/${model}_$pathName.csv';
      debugPrint('🔍 Loading path from: $assetPath');
      final csvString = await rootBundle.loadString(assetPath);
      final lines = csvString.trim().split('\n');
      
      final coordinates = <Offset>[];
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        if (trimmed == 'break') {
          // Sub-path separator (e.g. left foot / right foot)
          if (coordinates.isNotEmpty) coordinates.add(kPathBreak);
          continue;
        }
        final parts = trimmed.split(',');
        if (parts.length >= 2) {
          final x = double.tryParse(parts[0].trim()) ?? 0;
          final y = double.tryParse(parts[1].trim()) ?? 0;
          coordinates.add(Offset(x, y));
        }
      }
      
      return coordinates;
    } on Exception catch (e) {
      print('Error loading absolute path $pathName: $e');
      return [];
    }
  }
  
  /// Load a JSON path file containing multiple named path arrays
  /// Returns a map where keys are path names and values are coordinate lists
  /// JSON format: { "paths": { "pathName": [[x1,y1], [x2,y2], ...], ... } }
  Future<Map<String, List<Offset>>> loadJsonPaths(String fileName, String model) async {
    try {
      final assetPath = 'assets/body_paths/${model}_$fileName.json';
      debugPrint('🔍 Loading JSON paths from: $assetPath');
      final jsonString = await rootBundle.loadString(assetPath);
      final jsonData = json.decode(jsonString) as Map<String, dynamic>;
      
      final result = <String, List<Offset>>{};
      
      final pathsData = jsonData['paths'] as Map<String, dynamic>?;
      if (pathsData == null) {
        debugPrint('⚠️ No "paths" key found in JSON');
        return result;
      }
      
      for (final entry in pathsData.entries) {
        final pathName = entry.key;
        final pointsList = entry.value as List<dynamic>;
        final coordinates = <Offset>[];
        
        for (final point in pointsList) {
          if (point is List && point.length >= 2) {
            final x = (point[0] as num).toDouble();
            final y = (point[1] as num).toDouble();
            coordinates.add(Offset(x, y));
          }
        }
        
        result[pathName] = coordinates;
        debugPrint('📍 Loaded path "$pathName" with ${coordinates.length} points');
      }
      
      return result;
    } on Exception catch (e) {
      debugPrint('Error loading JSON paths $fileName: $e');
      return {};
    }
  }
  
  /// Try to load path as JSON first, fall back to CSV if not found
  /// For JSON, returns the first path in the file
  /// For CSV, returns the single path array
  Future<List<Offset>> loadAbsolutePathAuto(String pathName, String model) async {
    // First try JSON format
    try {
      final jsonAssetPath = 'assets/body_paths/${model}_$pathName.json';
      final jsonString = await rootBundle.loadString(jsonAssetPath);
      final jsonData = json.decode(jsonString) as Map<String, dynamic>;
      
      final pathsData = jsonData['paths'] as Map<String, dynamic>?;
      if (pathsData != null && pathsData.isNotEmpty) {
        // Return the first path in the file
        final firstPath = pathsData.values.first as List<dynamic>;
        final coordinates = <Offset>[];
        for (final point in firstPath) {
          if (point is List && point.length >= 2) {
            final x = (point[0] as num).toDouble();
            final y = (point[1] as num).toDouble();
            coordinates.add(Offset(x, y));
          }
        }
        debugPrint('📍 Loaded JSON path $pathName with ${coordinates.length} points');
        return coordinates;
      }
    } catch (_) {
      // JSON not found or invalid, try CSV
    }
    
    // Fall back to CSV format
    return loadAbsolutePath(pathName, model);
  }
}

