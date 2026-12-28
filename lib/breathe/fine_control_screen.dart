import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config/theme.dart';
import '../glasses/glasses.dart';
import 'breathe_page.dart';

/// Fine control: how closely the games and drawings follow the breath. A
/// live line of the air in the nose, tuning to the wearer's own usual
/// breath, and how much a breath moves things.
class FineControlScreen extends StatefulWidget {
  const FineControlScreen({super.key});

  @override
  State<FineControlScreen> createState() => _FineControlScreenState();
}

class _FineControlScreenState extends State<FineControlScreen> with SingleTickerProviderStateMixin, BreathLed {
  static const breaths = 5, seconds = 8.0;
  final _line = <(double, double)>[]; // (time, flow)
  double _time = 0;
  int? _turnsLeft; // tuning: half breaths still to take
  bool? _was;
  String? _said;

  @override
  void onBreath(double dt, bool? breathingIn) {
    _time += dt;
    _line.add((_time, breath.fine ? breath.flow * (Glasses.instance?.fineGain ?? 1) : double.nan));
    _line.removeWhere((p) => p.$1 < _time - seconds);
    if (_turnsLeft case final left? when breath.fine && breathingIn != null) {
      if (_was != null && breathingIn != _was) {
        _turnsLeft = left - 1;
        if (left <= 1) _keep();
      }
      _was = breathingIn;
    }
  }

  Future<void> _keep() async {
    _turnsLeft = null;
    final kept = await Glasses.instance?.keepBreath() ?? false;
    if (mounted) setState(() => _said = kept ? 'Tuned to your breath' : 'Your breath could not be read clearly. Check the nose piece, and try again');
  }

  void _tune() => setState(() {
        _said = null;
        _was = null;
        _turnsLeft = breaths * 2 + 1;
        Glasses.instance?.learnBreath();
      });

  @override
  void dispose() {
    if (_turnsLeft != null) Glasses.instance?.stopLearning();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = Glasses.instance;
    final ink = pageInk;
    final soft = TextStyle(color: ink.withValues(alpha: 0.75), fontSize: 14);
    final on = g?.fineControl ?? false;
    final left = _turnsLeft;
    return BreathePage(
      title: 'Fine control',
      child: PictureAndControls(
        picture: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: CustomPaint(
              size: Size.infinite,
              painter: _AirPainter(_line, _time, breath.fullness, ink: ink, inward: AppTheme.primary, outward: Color.lerp(AppTheme.primary, const Color(0xFF6C7BE8), 0.75)!)),
        ),
        controls: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(children: [
              Text(
                !on
                    ? 'Off: things move at a steady pace'
                    : left != null
                        ? 'Breathe as you normally do'
                        : !breath.fine
                            ? 'Waiting for your breath'
                            : !breath.moving
                                ? 'Still'
                                : breath.breathingIn
                                    ? 'Breathing in'
                                    : 'Breathing out',
                textAlign: TextAlign.center,
                style: TextStyle(color: ink, fontSize: 22, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                left != null
                    ? '${(left / 2).ceil().clamp(1, breaths)} more'
                    : _said ?? 'The stronger the breath, the taller the line',
                textAlign: TextAlign.center,
                style: soft,
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                key: const ValueKey('fine-switch'),
                contentPadding: EdgeInsets.zero,
                title: Text('Follow every moment of my breath', style: TextStyle(color: ink, fontSize: 16)),
                subtitle: Text('In games, drawings and exercises', style: soft),
                value: on,
                activeThumbColor: AppTheme.primary,
                onChanged: (v) => g?.setFineControl(v),
              ),
              Row(children: [
                Text('Gentler', style: soft),
                Expanded(
                  child: Slider(
                    key: const ValueKey('fine-gain'),
                    min: 0.5,
                    max: 2,
                    divisions: 15,
                    value: g?.fineGain ?? 1,
                    activeColor: AppTheme.primary,
                    semanticFormatterCallback: (v) => 'A breath moves things ${(v * 100).round()} per cent',
                    onChanged: on ? (v) => g?.setFineGain(v) : null,
                  ),
                ),
                Text('Livelier', style: soft),
              ]),
              const SizedBox(height: 6),
              Wrap(spacing: 10, runSpacing: 4, alignment: WrapAlignment.center, children: [
                FilledButton(
                  key: const ValueKey('fine-tune'),
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent),
                  onPressed: on && left == null && breath.live ? _tune : null,
                  child: const Text('Tune to my breath'),
                ),
                if (g?.breathKept ?? false)
                  TextButton(
                    onPressed: left != null ? null : () => g?.forgetBreath(),
                    child: Text('Forget my tuning', style: TextStyle(color: ink)),
                  ),
              ]),
              const SizedBox(height: 14),
            ]),
          ),
        ],
      ),
    );
  }
}

/// The last few seconds of air: above the line in, below it out.
class _AirPainter extends CustomPainter {
  final List<(double, double)> line;
  final double now, fullness;
  final Color ink, inward, outward;
  const _AirPainter(this.line, this.now, this.fullness, {required this.ink, required this.inward, required this.outward});

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2, tall = size.height * 0.44 / 1.8, right = size.width - 34;
    canvas.drawLine(Offset(0, mid), Offset(right, mid), Paint()..color = ink.withValues(alpha: 0.25));
    for (final up in const [true, false]) {
      final path = Path();
      var open = false;
      double x = 0;
      void close() {
        if (open) path.lineTo(x, mid);
        open = false;
      }

      for (final (t, f) in line) {
        if (f.isNaN) {
          close();
          continue;
        }
        x = right - (now - t) / _FineControlScreenState.seconds * right;
        final v = up ? f.clamp(0.0, 1.8) : f.clamp(-1.8, 0.0);
        if (!open) path.moveTo(x, mid);
        open = true;
        path.lineTo(x, mid - v * tall);
      }
      close();
      canvas.drawPath(path, Paint()..color = (up ? inward : outward).withValues(alpha: 0.55));
    }
    // how full
    final bar = Rect.fromLTRB(size.width - 14, size.height * 0.06, size.width - 4, size.height * 0.94);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(5)), Paint()..color = ink.withValues(alpha: 0.12));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(bar.left, bar.bottom - bar.height * fullness, bar.right, bar.bottom), const Radius.circular(5)),
        Paint()..color = inward);
  }

  @override
  bool shouldRepaint(_AirPainter old) => true;
}
