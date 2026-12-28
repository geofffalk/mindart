import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A person using the app (22 Nov 2026, user: different users, each with their own calibration and history). The id
/// goes to the glasses (U), which keep that person's calibration and tag their minutes with it.
class Profile {
  final String id; // 8 hex digits
  final String name;
  final String? pinHash; // sha256(salt + pin); null = no PIN
  final String salt;
  const Profile(this.id, this.name, this.pinHash, this.salt);

  bool get hasPin => pinHash != null;
  bool checkPin(String pin) => pinHash == _hash(salt, pin);

  Profile copyWith({String? name, String? pin, bool clearPin = false}) =>
      Profile(id, name ?? this.name, clearPin ? null : (pin != null ? _hash(salt, pin) : pinHash), salt);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'pin': pinHash, 'salt': salt};
  static Profile fromJson(Map<String, dynamic> j) =>
      Profile(j['id'] as String, j['name'] as String, j['pin'] as String?, j['salt'] as String? ?? '');

  static String _hash(String salt, String pin) => sha256.convert(utf8.encode('$salt:$pin')).toString();
}

/// The profiles on this phone. Usually one (each person their own phone); a shared phone can hold several, each with
/// an optional PIN. Each has its own record database and saved reports.
class Profiles extends ChangeNotifier {
  static final Profiles instance = Profiles._();
  Profiles._();

  List<Profile> _all = [];
  String? _activeId;
  final Set<String> _unlocked = {};

  List<Profile> get all => List.unmodifiable(_all);
  Profile get active => _all.firstWhere((p) => p.id == _activeId, orElse: () => _all.first);
  bool get activeLocked => active.hasPin && !_unlocked.contains(active.id);
  bool isUnlocked(String id) => !_all.firstWhere((p) => p.id == id).hasPin || _unlocked.contains(id);

  static String _newId() {
    final r = Random.secure();
    var id = '';
    while (id.isEmpty || id == '00000000') {
      id = List.generate(4, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join().toUpperCase();
    }
    return id;
  }

  static String _newSalt() => List.generate(8, (_) => Random.secure().nextInt(256).toRadixString(16)).join();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('profiles');
    confirmed = p.getBool('glasses_wearer_known') ?? false;
    if (raw != null) {
      _all = (jsonDecode(raw) as List).map((j) => Profile.fromJson(j as Map<String, dynamic>)).toList();
    }
    if (_all.isEmpty) {
      // First run (or the app from before profiles): one profile owns everything recorded so far
      final first = Profile(_newId(), 'Me', null, _newSalt());
      _all = [first];
      await _adoptLegacyFiles(first.id);
    }
    _activeId = p.getString('active_profile') ?? _all.first.id;
    if (!_all.any((x) => x.id == _activeId)) _activeId = _all.first.id;
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('profiles', jsonEncode(_all.map((x) => x.toJson()).toList()));
    if (_activeId != null) await p.setString('active_profile', _activeId!);
  }

  /// Files from before profiles (record.db, reports/) move to the first profile
  static Future<void> _adoptLegacyFiles(String id) async {
    final dir = (await getApplicationDocumentsDirectory()).path;
    final db = File('$dir/record.db');
    if (await db.exists()) await db.rename('$dir/record_$id.db');
    final reports = Directory('$dir/reports');
    if (await reports.exists()) {
      final to = Directory('$dir/reports_$id');
      await to.create(recursive: true);
      await for (final f in reports.list()) {
        if (f is File) await f.rename('${to.path}/${f.uri.pathSegments.last}');
      }
    }
  }

  /// The glasses already know somebody ([id], [name]) and it's this person: carry on as them, with their calibration
  /// and the minutes the glasses still hold (Inner Lands: BreathSense was an app of its own before)
  Future<void> adopt(String id, String name) async {
    final was = active;
    if (!_all.any((x) => x.id == id)) _all.add(Profile(id, name.isEmpty ? 'Me' : name, was.pinHash, was.salt));
    _all.removeWhere((x) => x.id == was.id);
    _activeId = id;
    await _save();
    await confirm();
    notifyListeners();
  }

  /// Whether this phone has settled who is wearing the glasses. Until then it doesn't tell the glasses (that would
  /// start a new person on them)
  bool confirmed = false;
  Future<void> confirm() async {
    confirmed = true;
    await (await SharedPreferences.getInstance()).setBool('glasses_wearer_known', true);
  }

  Future<Profile> add(String name, {String? pin}) async {
    var p = Profile(_newId(), name, null, _newSalt());
    if (pin != null && pin.isNotEmpty) p = p.copyWith(pin: pin);
    _all.add(p);
    _unlocked.add(p.id);
    await _save();
    notifyListeners();
    return p;
  }

  Future<void> update(Profile p) async {
    final i = _all.indexWhere((x) => x.id == p.id);
    if (i < 0) return;
    _all[i] = p;
    await _save();
    notifyListeners();
  }

  /// Switch; a profile with a PIN must be unlocked first (unlock())
  Future<void> switchTo(String id) async {
    if (!_all.any((x) => x.id == id)) return;
    _activeId = id;
    await _save();
    notifyListeners();
  }

  bool unlock(String id, String pin) {
    final p = _all.firstWhere((x) => x.id == id);
    if (!p.hasPin || p.checkPin(pin)) {
      _unlocked.add(id);
      notifyListeners();
      return true;
    }
    return false;
  }

  void lock(String id) {
    _unlocked.remove(id);
    notifyListeners();
  }

  /// Remove a profile and its data on this phone (its calibration on the glasses stays until its slot is reused)
  Future<void> remove(String id) async {
    if (_all.length <= 1) return;
    _all.removeWhere((x) => x.id == id);
    if (_activeId == id) _activeId = _all.first.id;
    final dir = (await getApplicationDocumentsDirectory()).path;
    for (final f in [File('$dir/record_$id.db'), File('$dir/record_$id.db-journal')]) {
      if (await f.exists()) await f.delete();
    }
    final r = Directory('$dir/reports_$id');
    if (await r.exists()) await r.delete(recursive: true);
    await _save();
    notifyListeners();
  }
}
