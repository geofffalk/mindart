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
        _back = null,
        _unhurried = 1;

  /// Fine control: how far each side was drawn (1 = just right). [_unhurried]:
  /// 1, or less for a breath gulped or puffed out in under half its side.
  const BreathBox.drawn(this.side, this.rise, double across, this.drop, double back, this._unhurried)
      : first = side,
        second = side,
        _across = across,
        _back = back;

  final double rise, drop, _unhurried;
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
      return (25 * _unhurried * (good(rise) + good(across) + good(drop) + good(back))).round();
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
  double _slowest = 1;
  /// A breath drawn as one side, in usual breaths: finds the wearer's own
  /// (box breathing is often fuller than their usual).
  double _tall = 1;

  /// Air still for this long is a hold: its time counts from when it stopped.
  static const stopped = 0.25;

  BreathBox? _fine(double dt, bool breathingIn, double climb, double stillFor) {
    final was = _was;
    _was = breathingIn;
    final still = stillFor >= stopped;
    void to(int seg, [double from = 0]) {
      _seg = seg;
      _sofar = from;
      _len[seg] = seg.isOdd ? from / _side : 0;
    }

    void begin() {
      _begin();
      _len.fillRange(0, 4, 0);
      _slowest = 1;
      to(0);
    }

    if (_seg == null) {
      if (was == false && breathingIn) begin();
      return null;
    }
    _sofar += dt;
    final seg = _seg!;
    // (0 and 1 are the breath in and its hold; 2 and 3 the breath out and its)
    final turned = breathingIn != (seg < 2);
    if (turned) {
      if (_len[seg < 2 ? 0 : 2] < 0.35) {
        // a sniff or a wobble, not a side: begin again
        _seg = null;
        _drawing = false;
        if (breathingIn) begin();
        return null;
      }
      if (seg < 2) {
        if (seg == 0) _hurry();
        _in = false;
        to(2);
        return null;
      }
      if (seg == 2) _hurry();
      final box = BreathBox.drawn(_side, _len[0], _len[1], _len[2], _len[3], _slowest);
      _tall = (_tall * (1 + 0.7 * ((_len[0] + _len[2]) / 2 - 1))).clamp(0.45, 2.5);
      done.add(box);
      begin();
      return box;
    }
    if (seg.isEven) {
      _len[seg] = math.min(1.8, _len[seg] + climb.abs() * dt / _tall);
      if (still && _len[seg] >= 0.35) {
        _hurry();
        to(seg + 1, stillFor);
      }
    } else if (!still && _len[seg] < 0.25 && climb.abs() > 0.12) {
      // it only paused: the same side goes on
      _seg = seg - 1;
      _len[seg] = 0;
      _sofar = _side * 0.5;
    } else {
      _len[seg] = math.min(1.8, _sofar / _side);
      if (_sofar > _side * 3) {
        _seg = null;
        _drawing = false; // wandered off
      }
    }
    return null;
  }

  void _hurry() => _slowest = math.min(_slowest, (_sofar / (_side * 0.5)).clamp(0.3, 1.0));

  /// Where a pen keeping perfect time would be (fine control).
  Offset? get guide {
    if (_seg == null) return null;
    final k = math.min(1.0, _sofar / _side);
    return switch (_seg!) { 0 => Offset(0, k), 1 => Offset(k, 1), 2 => Offset(1, 1 - k), _ => Offset(1 - k, 0) };
  }

  /// The guide for now: 0 in, 1 hold, 2 out, 3 hold; null before the first.
  int? get part => !_drawing ? null : _seg ?? (_in ? 0 : 2) + (_t < _side ? 0 : 1);

  /// Seconds left of this part (0 once it's time to turn).
  double get left => !_drawing ? 0 : _seg != null ? math.max(0, _side - _sofar) : math.max(0, (_t < _side ? _side : 2 * _side) - _t);

  void bigger() => side = math.min(largest, side + step);
  void smaller() => side = math.max(smallest, side - step);

  /// Moves on; returns the box just closed, if one was.
  /// [climb] and [stillFor]: the air itself (fine control); null: only the
  /// breath's direction is known.
  BreathBox? tick(double dt, bool? breathingIn, {double? climb, double stillFor = 0}) {
    if (breathingIn == null) return null; // nothing sensed: it waits
    if (climb != null) return _fine(dt, breathingIn, climb, stillFor);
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
        at += const [Offset(0, 1), Offset(1, 0), Offset(0, -1), Offset(-1, 0)][i] * (i.isOdd ? math.min(over, _len[i]) : _len[i]);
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

  /// A hold kept too long runs on past the corner, but only so far.
  static const over = 1.15;

  /// A finished box as drawn, in the same square.
  static List<Offset> outline(BreathBox b) => b._across != null
      ? _drawn(b, math.min(over, b.top), math.min(over, b.bottom))
      :
      [Offset.zero, Offset(0, b.rise), Offset(b.top, b.rise), Offset(b.top, b.rise - b.drop), Offset(b.top - b.bottom, b.rise - b.drop)];

  static List<Offset> _drawn(BreathBox b, double top, double bottom) =>
      [Offset.zero, Offset(0, b.rise), Offset(top, b.rise), Offset(top, b.rise - b.drop), Offset(top - bottom, b.rise - b.drop)];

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
