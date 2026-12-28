import 'dart:math' as math;
import 'dart:ui';

/// Drawing boxes with the breath (box breathing: in, hold, out, hold, each
/// side as long as the others).
///
/// The glasses see a breath change direction, not a breath being held. So of
/// a box's four corners two are the wearer's own: where the top ends (the
/// breath turning out) and where the box closes (turning in again). The other
/// two are the guide's, a side's length after each. A box is square when both
/// turns come two sides apart.
///
/// With fine control all four corners are the wearer's: the air itself draws
/// the box up and down, as fast and as far as it moves, and the still time
/// after draws it across ([BreathBox.drawn]).
class BreathBox {
  /// The side asked for, seconds.
  final double side;

  /// How long the breath went in-and-held, and out-and-held (seconds).
  final double first, second;
  const BreathBox(this.side, this.first, this.second)
      : rise = 1,
        drop = 1,
        _across = null,
        _back = null;

  /// Fine control: how far each side was drawn (1 = just right).
  const BreathBox.drawn(this.side, this.rise, double across, this.drop, double back)
      : first = side,
        second = side,
        _across = across,
        _back = back;

  final double rise, drop;
  final double? _across, _back;

  /// The top's and the bottom's drawn lengths, as shares of a side (1 = just
  /// right): what the wearer's two turns made of them.
  double get top => _across?.clamp(0.0, 1.8) ?? ((first - side) / side).clamp(0.05, 1.8);
  double get bottom => _back?.clamp(0.0, 1.8) ?? ((second - side) / side).clamp(0.05, 1.8);

  /// Turns are read ten times a second and a little unevenly: nobody is
  /// marked down for less than this.
  static const fair = 0.35;

  /// 0..100: how square. A turn a whole side out scores nothing for its half.
  int get square {
    final across = _across, back = _back;
    if (across != null && back != null) {
      // each side for itself; nobody is marked down for a twelfth
      double good(double got) => math.max(0.0, 1 - math.max(0.0, (got - 1).abs() - 0.08) / 0.8);
      return (25 * (good(rise) + good(across) + good(drop) + good(back))).round();
    }
    double half(double got) {
      final off = math.max(0.0, (got - 2 * side).abs() - fair);
      return math.max(0.0, 1 - off / side);
    }

    return (100 * (half(first) + half(second)) / 2).round();
  }
}

enum BoxLayout { lattice, tunnel }

/// One sitting of boxes: follows the breath's direction and draws.
class BoxDrawing {
  BoxDrawing({this.side = 4, this.layout = BoxLayout.lattice});

  static const smallest = 3.0, largest = 6.0, step = 0.5;

  /// The side of the next box; the one being drawn keeps its own.
  double side;
  BoxLayout layout;
  final List<BreathBox> done = [];

  bool _drawing = false;
  double _side = 4;
  double _t = 0; // into this half
  bool _in = true;
  double _first = 0;
  bool? _was;

  bool get drawing => _drawing;
  double get sideNow => _drawing ? _side : side;

  // ---- fine control: the side being drawn (0 up, 1 across, 2 down, 3 back),
  // how long it has gone on and how far each is
  int? _seg;
  double _sofar = 0;
  final _len = [0.0, 0.0, 0.0, 0.0];

  /// The wearer's own box breath, how strongly it goes on the whole: a slow
  /// breath is a gentle one, and must still take the pen all the way.
  double _mean = 0.4;
  double _air = 0, _airFor = 0;

  /// A new side only begins once this much of it has been breathed: the bead
  /// drifting at the end of a hold isn't a breath.
  static const begun = 0.06;
  double _starting = 0, _startFor = 0;

  /// Air still for this long is a hold: its time counts from when it stopped.
  static const stopped = 0.25;

  /// How far ahead of the pen the guide may go. It leads; it never leaves.
  static const lead = 0.12;

  /// Sides a second. At the wearer's own box pace a side takes just its time;
  /// stronger is quicker and gentler slower, within reach of each other.
  double _speed(double flow) => (0.4 + 0.6 * flow.abs() / _mean).clamp(0.5, 1.5) / _side;

  BreathBox? _fine(double dt, bool breathingIn, double flow, double stillFor, bool going) {
    final was = _was;
    _was = breathingIn;
    void to(int seg, {double from = 0, double seconds = 0}) {
      _seg = seg;
      _sofar = seconds;
      _len[seg] = from;
      _starting = _startFor = 0;
      _air = _airFor = 0;
    }

    void begin() {
      final from = _starting, seconds = _startFor;
      _begin();
      _len.fillRange(0, 4, 0);
      to(0, from: from, seconds: seconds);
    }

    if (_seg == null) {
      _drawing = false; // (one begun before fine control came on is let go)
      if (was == false && breathingIn) _waiting = true;
      if (!breathingIn) _waiting = false;
      if (_waiting && _begins(dt, flow)) begin();
      return null;
    }
    _sofar += dt;
    final seg = _seg!;
    // (0 and 1 are the breath in and its hold; 2 and 3 the breath out and its)
    if (breathingIn != (seg < 2)) {
      if (_begins(dt, flow)) {
        _learn();
        if (_len[seg < 2 ? 0 : 2] < 0.35) {
          // a sniff or a wobble, not a side: begin again
          _seg = null;
          _drawing = _waiting = false;
          if (breathingIn) begin();
          return null;
        }
        if (seg < 2) {
          _in = false;
          to(2, from: _starting, seconds: _startFor);
          return null;
        }
        final box = BreathBox.drawn(_side, _len[0], _len[1], _len[2], _len[3]);
        done.add(box);
        begin();
        return box;
      }
      // (not yet a breath: a hold goes on)
      if (seg.isOdd) _hold(seg);
      return null;
    }
    _starting = _startFor = 0;
    if (seg.isEven) {
      final moves = flow != 0;
      if (moves) {
        _air += flow.abs() * dt;
        _airFor += dt;
      }
      // (the end of a breath is too faint to measure but still a breath)
      if (moves || going) _len[seg] = math.min(1, _len[seg] + _speed(flow) * dt);
      if (stillFor >= stopped && _len[seg] >= 0.35 && (!going || _len[seg] >= 1)) {
        _learn();
        to(seg + 1, seconds: stillFor);
        _hold(seg + 1);
      }
    } else if (stillFor == 0 && _sofar < _side * 0.25 && _len[seg - 1] < 0.95) {
      // it only paused: the same side goes on
      _seg = seg - 1;
      _len[seg] = 0;
      _sofar += _len[seg - 1] * _side;
    } else {
      _hold(seg);
    }
    return null;
  }

  bool _waiting = false;

  bool _begins(double dt, double flow) {
    if (flow == 0) {
      _starting = _startFor = 0;
      return false;
    }
    _starting += _speed(flow) * dt;
    _startFor += dt;
    return _starting >= begun;
  }

  void _hold(int seg) {
    // (as long as it was really held, less a breath just beginning)
    _len[seg] = math.min(1.8, math.max(0, _sofar - _startFor) / _side);
    if (_sofar > _side * 3) {
      _seg = null;
      _drawing = _waiting = false; // wandered off
    }
  }

  void _learn() {
    if (_airFor > 1) _mean = (_mean + ((_air / _airFor).clamp(0.1, 1.5) - _mean) * 0.5);
    _air = _airFor = 0;
  }

  /// Just ahead of the pen, at the box's own pace: it shows the way to go and
  /// waits for whoever is slower (fine control).
  Offset? get guide {
    if (_seg == null) return null;
    final at = _len[_seg!];
    final k = math.min(1.0, math.max(at + 0.03, math.min(_sofar / _side + 0.05, at + lead)));
    final from = pen!.$1[pen!.$1.length - 2];
    return switch (_seg!) {
      0 => Offset(0, k),
      1 => Offset(k, from.dy),
      2 => Offset(from.dx, from.dy - k * _len[0]),
      _ => Offset(from.dx - k * from.dx, from.dy),
    };
  }

  /// The guide for now: 0 in, 1 hold, 2 out, 3 hold; null before the first.
  int? get part => !_drawing ? null : _seg ?? (_in ? 0 : 2) + (_t < _side ? 0 : 1);

  /// Seconds left of this part (0 once it's time to turn).
  double get left => !_drawing ? 0 : _seg != null ? math.max(0, _side - _sofar) : math.max(0, (_t < _side ? _side : 2 * _side) - _t);

  void bigger() => side = math.min(largest, side + step);
  void smaller() => side = math.max(smallest, side - step);

  /// Moves on; returns the box just closed, if one was.
  /// Fine control: [air], how strongly it moves just now; [stillFor], how long
  /// it hasn't; [going], the breath isn't over though too faint to measure.
  /// [air] null: only the breath's direction is known.
  BreathBox? tick(double dt, bool? breathingIn, {double? air, double stillFor = 0, bool going = false}) {
    if (breathingIn == null) return null; // nothing sensed: it waits
    if (air != null) return _fine(dt, breathingIn, air, stillFor, going);
    if (_seg != null) {
      _seg = null; // (fine control has gone: this box can't be finished)
      _drawing = false;
    }
    final was = _was;
    _was = breathingIn;
    if (!_drawing) {
      if (was == false && breathingIn) _begin();
      return null;
    }
    _t += dt;
    if (_in && !breathingIn) {
      // too soon to be the top's end (a sniff, a wobble): begin again
      if (_t < _side * 0.6) {
        _drawing = false;
        return null;
      }
      _first = _t;
      _in = false;
      _t = 0;
    } else if (!_in && breathingIn) {
      final box = BreathBox(_side, _first, _t);
      done.add(box);
      _begin();
      return box;
    } else if (_t > _side * 3.2) {
      _drawing = false; // wandered off: the next breath in starts a new one
    }
    return null;
  }

  void _begin() {
    _drawing = true;
    _side = side;
    _in = true;
    _t = 0;
  }

  /// The box being drawn as a line, in a square of side 1 (y up), and where
  /// its pen is.
  (List<Offset>, Offset)? get pen {
    if (!_drawing) return null;
    final pts = <Offset>[Offset.zero];
    if (_seg case final seg?) {
      var at = Offset.zero;
      for (var i = 0; i <= seg; i++) {
        at += switch (i) {
          0 => Offset(0, _len[0]),
          1 => Offset(math.min(over, _len[1]), 0),
          2 => Offset(0, -_len[2] * _len[0]),
          _ => Offset(-math.min(over, _len[3]) * math.min(over, _len[1]), 0),
        };
        pts.add(at);
      }
      return (pts, at);
    }
    if (_in) {
      pts.add(Offset(0, math.min(1, _t / _side)));
      if (_t > _side) pts.add(Offset(math.min(1.8, _t / _side - 1), 1));
    } else {
      final top = BreathBox(_side, _first, 2 * _side).top;
      pts
        ..add(const Offset(0, 1))
        ..add(Offset(top, 1))
        ..add(Offset(top, 1 - math.min(1, _t / _side)));
      if (_t > _side) pts.add(Offset(top - math.min(1.8, _t / _side - 1), 0));
    }
    return (pts, pts.last);
  }

  /// The pen waits at each corner: a hold kept too long costs, but the box
  /// stays a box.
  static const over = 1.0;

  /// A finished box as drawn, in the same square.
  static List<Offset> outline(BreathBox b) => b._across != null
      ? _drawn(b, math.min(over, b.top), math.min(over, b.bottom))
      :
      [Offset.zero, Offset(0, b.rise), Offset(b.top, b.rise), Offset(b.top, b.rise - b.drop), Offset(b.top - b.bottom, b.rise - b.drop)];

  static List<Offset> _drawn(BreathBox b, double top, double bottom) =>
      [
        Offset.zero,
        Offset(0, b.rise),
        Offset(top, b.rise),
        Offset(top, b.rise * (1 - b.drop)),
        Offset(top * (1 - bottom), b.rise * (1 - b.drop)),
      ];

  int get average => done.isEmpty ? 0 : (done.fold<int>(0, (a, b) => a + b.square) / done.length).round();

  /// The sitting's score: every box counts for how square it is, and more
  /// for each good one straight after another.
  int get score {
    var sum = 0, run = 0;
    for (final b in done) {
      run = b.square >= 80 ? run + 1 : 0;
      sum += b.square + (run > 1 ? 10 * math.min(run - 1, 5) : 0);
    }
    return sum;
  }
}
