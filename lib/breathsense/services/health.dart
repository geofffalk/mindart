import 'ble_service.dart';

/// How the glasses themselves are doing, from the lines they send (Inner Lands: for finding what's wrong when a
/// reading isn't there). Counts lines as they arrive; read about once a second.
class GlassesHealth {
  final BleService ble;
  GlassesHealth(this.ble) {
    ble.lineListeners.add(_line);
  }

  void dispose() => ble.lineListeners.remove(_line);

  final Stopwatch _clock = Stopwatch()..start();
  final List<(double, String)> _seen = [];
  double get _now => _clock.elapsedMilliseconds / 1000;

  // N: rhythm strength, breath swing (C), the least swing that counts, on the head
  double? strength, swing, floor;
  bool? onHead;
  double? beadC;
  int? uptimeS, starts;

  void _line(String line) {
    final t = _now;
    _seen.add((t, line.isEmpty ? '' : line[0]));
    _seen.removeWhere((s) => t - s.$1 > 10);
    final p = line.split(',');
    switch (p[0]) {
      case 'N' when p.length > 9:
        strength = double.tryParse(p[6]);
        swing = double.tryParse(p[7]);
        floor = double.tryParse(p[8]);
        onHead = p[9].trim() == '1';
      case 'F' when p.length > 2:
        beadC = (int.tryParse(p[2].trim()) ?? 0) / 10;
      case 'Z' when p.length > 3:
        uptimeS = int.tryParse(p[2].trim());
        starts = int.tryParse(p[3].trim());
    }
  }

  /// Lines a second of one kind over the last 10 s.
  double rate(String kind) {
    final span = _now.clamp(1.0, 10.0);
    return _seen.where((s) => s.$2 == kind).length / span;
  }

  /// The share of the live readings (25 pulse and 10 breath lines a second) that arrive, 0..1.
  double get link => ((rate('H') + rate('B')) / 35).clamp(0.0, 1.0);

  /// Lines kept from the last 10 s (few: too soon to judge the link).
  int get kept => _seen.length;
}
