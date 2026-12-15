import '../utils/body_path_geometry.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../models/meditation.dart';

/// Metadata for meditation list display
class MeditationInfo {
  final int id;
  final String title;
  final String description;
  final String assetPath;

  const MeditationInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.assetPath,
  });
}

/// Service for loading and managing meditations
class MeditationService {
  static const List<MeditationInfo> _availableMeditations = [
    MeditationInfo(
      id: 0,
      title: 'Relaxation - Short',
      description: 'A short relaxation meditation',
      assetPath: 'assets/meditations/meditation_0.json',
    ),
    MeditationInfo(
      id: 1,
      title: 'Relaxation - Long',
      description: 'A longer relaxation meditation',
      assetPath: 'assets/meditations/meditation_1.json',
    ),
    MeditationInfo(
      id: 2,
      title: 'Body Scan - Short',
      description: 'Quick body scan meditation',
      assetPath: 'assets/meditations/meditation_3.json', // ~22 min
    ),
    MeditationInfo(
      id: 3,
      title: 'Body Scan - Long',
      description: 'Full body scan meditation',
      assetPath: 'assets/meditations/meditation_2.json', // ~37 min
    ),
    MeditationInfo(
      id: 4,
      title: 'Transformation - Long', // Beginner (Body Area Transformation)
      description: 'Transformation meditation for emotional release',
      assetPath: 'assets/meditations/meditation_4.json',
    ),
    MeditationInfo(
      id: 5,
      title: 'Situational Processing - Situations',
      description: 'Process difficult situations mindfully',
      // "Transforming a situation": the original app's Situations button
      // (tag 7). Until Dec 2026 this wrongly pointed at meditation_5.
      assetPath: 'assets/meditations/meditation_7.json',
    ),
    MeditationInfo(
      id: 6,
      title: 'Situational Processing - Emotions',
      description: 'Transforming an emotion',
      assetPath: 'assets/meditations/meditation_6.json',
    ),
    MeditationInfo(
      id: 7,
      title: 'Transformation - Short', // Advanced (Quick Transformation)
      description: 'A shorter Transformation',
      assetPath: 'assets/meditations/meditation_5.json',
    ),
    MeditationInfo(
      id: 8,
      title: 'Situational Processing - Discomfort',
      description: 'Transforming discomfort',
      assetPath: 'assets/meditations/meditation_8.json',
    ),
    // Explore: body-awareness art practices (tool/gen_explore_meditations.py;
    // words on screen, no audio yet; drafts for review)
    MeditationInfo(
      id: 9,
      title: 'Explore - Felt Sense',
      description: 'Sensing a feeling in the body, drawing it, and noticing it shift',
      assetPath: 'assets/meditations/meditation_9.json',
    ),
    MeditationInfo(
      id: 10,
      title: 'Explore - Clearing a Space',
      description: 'Setting concerns down and drawing the place that feels all right',
      assetPath: 'assets/meditations/meditation_10.json',
    ),
    MeditationInfo(
      id: 11,
      title: 'Explore - Safe Place',
      description: 'A calm inner place, felt in the body and drawn',
      assetPath: 'assets/meditations/meditation_11.json',
    ),
    MeditationInfo(
      id: 12,
      title: 'Explore - Body Map',
      description: 'Mapping a feeling onto the body in colour, shape and line',
      assetPath: 'assets/meditations/meditation_12.json',
    ),
    MeditationInfo(
      id: 13,
      title: 'Explore - Breath',
      description: 'Drawing before and after a short breath practice',
      assetPath: 'assets/meditations/meditation_13.json',
    ),
    MeditationInfo(
      id: 14,
      title: 'Explore - Inner Helper',
      description: 'A wise, kind presence, felt in the body and drawn',
      assetPath: 'assets/meditations/meditation_14.json',
    ),
    MeditationInfo(
      id: 15,
      title: 'Explore - Inner Listening',
      description: 'Listening to a feeling in the body until it shifts (Focusing)',
      assetPath: 'assets/meditations/meditation_15.json',
    ),
    MeditationInfo(
      id: 16,
      title: 'Explore - Turning Toward',
      description: 'Meeting a difficult feeling with kindness (RAIN)',
      assetPath: 'assets/meditations/meditation_16.json',
    ),
    MeditationInfo(
      id: 17,
      title: 'Explore - Colour Breathing',
      description: 'Breathing a soothing colour in to where a feeling sits',
      assetPath: 'assets/meditations/meditation_17.json',
    ),
    MeditationInfo(
      id: 18,
      title: 'Explore - Tension and Release',
      description: 'Gently tightening and letting go, part by part',
      assetPath: 'assets/meditations/meditation_18.json',
    ),
    MeditationInfo(
      id: 19,
      title: 'Explore - Balloon',
      description: 'Letting a worry float away',
      assetPath: 'assets/meditations/meditation_19.json',
    ),
    MeditationInfo(
      id: 20,
      title: 'Explore - Inner Weather',
      description: 'Your feelings as weather, drawn as they are, then a little kinder',
      assetPath: 'assets/meditations/meditation_20.json',
    ),
  ];

  /// Get list of available meditations
  List<MeditationInfo> get availableMeditations => _availableMeditations;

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

