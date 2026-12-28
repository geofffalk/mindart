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
class BreathBox {
  /// The side asked for, seconds.
  final double side;

  /// How long the breath went in-and-held, and out-and-held (seconds).
  final double first, second;
  const BreathBox(this.side, this.first, this.second);

  /// The top's and the bottom's drawn lengths, as shares of a side (1 = just
  /// right): what the wearer's two turns made of them.
  double get top => ((first - side) / side).clamp(0.05, 1.8);
  double get bottom => ((second - side) / side).clamp(0.05, 1.8);

  /// Turns are read ten times a second and a little unevenly: nobody is
  /// marked down for less than this.
  static const fair = 0.35;

  /// 0..100: how square. A turn a whole side out scores nothing for its half.
  int get square {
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

  /// The guide for now: 0 in, 1 hold, 2 out, 3 hold; null before the first.
  int? get part => !_drawing ? null : (_in ? 0 : 2) + (_t < _side ? 0 : 1);

  /// Seconds left of this part (0 once it's time to turn).
  double get left => !_drawing ? 0 : math.max(0, (_t < _side ? _side : 2 * _side) - _t);

  void bigger() => side = math.min(largest, side + step);
  void smaller() => side = math.max(smallest, side - step);

  /// Moves on; returns the box just closed, if one was.
  BreathBox? tick(double dt, bool? breathingIn) {
    if (breathingIn == null) return null; // nothing sensed: it waits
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

  /// A finished box as drawn, in the same square.
  static List<Offset> outline(BreathBox b) =>
      [Offset.zero, const Offset(0, 1), Offset(b.top, 1), Offset(b.top, 0), Offset(b.top - b.bottom, 0)];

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
