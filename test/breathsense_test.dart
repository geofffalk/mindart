// BreathSense inside Inner Lands, from the glasses' lines up (a stand-in
// headset, real parser, real database): who is wearing them, their minutes,
// quiet lights during a meditation, and the health card.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/breathsense/services/ble_service.dart';
import 'package:mindart_flutter/breathsense/services/health.dart';
import 'package:mindart_flutter/breathsense/services/profiles.dart';
import 'package:mindart_flutter/breathsense/services/record_db.dart';
import 'package:mindart_flutter/breathsense/services/therapy_service.dart';
import 'package:mindart_flutter/breathsense/widgets/health_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> until(bool Function() done, {int seconds = 8}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!done() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    dir = Directory.systemTemp.createTempSync('glasses_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    databaseFactory.setDatabasesPath(dir.path);
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  test('new to these glasses: asks who is wearing them, then their weeks come over', () async {
    SharedPreferences.setMockInitialValues({});
    await Profiles.instance.load();
    final ble = BleService.pretend();
    final t = TherapyService(ble);
    final health = GlassesHealth(ble);
    addTearDown(() {
      health.dispose();
      t.dispose();
      ble.dispose();
    });
    await until(() => t.askWearer != null);
    expect(t.askWearer, ('1A2B3C4D', 'Sam'));
    expect(Profiles.instance.active.id, isNot('1A2B3C4D'));
    await t.wearerIsMe();
    expect(Profiles.instance.active.id, '1A2B3C4D');
    expect(Profiles.instance.all, hasLength(1));
    expect(t.askWearer, isNull);
    await until(() => t.syncedRows > 0 && !t.syncing);
    final now = DateTime.now();
    if (now.hour >= 1) {
      expect(await RecordDb.minutes(DateTime(now.year, now.month, now.day), now), isNotEmpty);
    }
    await until(() => ble.heartActive && ble.beats.length > 3 && health.kept > 150, seconds: 10);
    expect(ble.heartActive, isTrue);
    expect(ble.breathActive, isTrue);
    expect(health.link, greaterThan(0.6));
    final rows = {for (final r in healthRows(ble, t, health)) r.name: r};
    expect(rows['Heart sensor']!.ok, isTrue);
    expect(rows['Nose sensor']!.ok, isTrue);
    // a quiet stretch and back
    await ble.send('S,P,10');
    expect(t.paused, isTrue);
    await ble.send('S,P,0');
    expect(t.paused, isFalse);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('a weak battery and lost skin say what to do', () async {
    SharedPreferences.setMockInitialValues({});
    final ble = BleService.silent();
    ble.debugLine('P,3500,8,0');
    ble.debugLine('M,N');
    ble.debugLine('K,0,0,0,0,0,0,0,0,0,-1,-1');
    await Profiles.instance.load();
    final t = TherapyService(ble);
    final h = GlassesHealth(ble);
    final rows = {for (final r in healthRows(ble, t, h)) r.name: r};
    expect(rows['Battery']!.ok, isFalse);
    expect(rows['Battery']!.tryThis, isNotNull);
    expect(rows['Heart sensor']!.tryThis, contains('skin'));
    t.dispose();
    ble.dispose();
  });
}
