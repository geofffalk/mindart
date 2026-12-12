import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../services/audio_recording_service.dart';
import 'hsl_color_picker.dart' show panelConstraints;

/// Opens the voice-note sheet. Returns the new recording, or null if nothing
/// changed (cancelled).
Future<Uint8List?> showVoiceNoteSheet(BuildContext context, {Uint8List? initialData}) {
  return showModalBottomSheet<Uint8List?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: panelConstraints(context), // below the top bar; landscape: not full width
    builder: (_) => AudioRecordDialog(initialData: initialData),
  );
}

enum _NoteState { ready, recording, recorded }

/// Voice note: record, listen back, save. One large button changes with the
/// state: record (crimson) -> stop (while recording) -> play/pause.
class AudioRecordDialog extends StatefulWidget {
  final int maxDurationSeconds;
  final Uint8List? initialData;

  const AudioRecordDialog({
    super.key,
    this.maxDurationSeconds = 120, // 2 minutes
    this.initialData,
  });

  @override
  State<AudioRecordDialog> createState() => _AudioRecordDialogState();
}

class _AudioRecordDialogState extends State<AudioRecordDialog> with SingleTickerProviderStateMixin {
  final AudioRecordingService _audio = AudioRecordingService();

  late _NoteState _state;
  Uint8List? _data;
  bool _changed = false; // a new recording was made in this sheet

  // recording
  final Stopwatch _recordClock = Stopwatch();
  Timer? _ticker;
  final List<double> _levels = [];
  StreamSubscription<double>? _levelSub;
  late final AnimationController _pulse;

  // playback
  bool _playing = false;
  bool _paused = false;
  Duration _position = Duration.zero;
  Duration _length = Duration.zero;
  // Position is timed here: Android reports raw-AAC positions unreliably
  // (an early estimate, then a jump back).
  final Stopwatch _playClock = Stopwatch();
  Timer? _playTicker;

  Color get _accent => AppTheme.accent; // crimson / neon pink
  Color get _ink => AppTheme.inkText;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    _data = widget.initialData;
    if (_data != null) {
      _state = _NoteState.recorded;
      _length = AudioRecordingService.aacDuration(_data!);
    } else {
      _state = _NoteState.ready;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _levelSub?.cancel();
    _playTicker?.cancel();
    _pulse.dispose();
    _audio.cancelRecording();
    _audio.stopPlayback();
    super.dispose();
  }

  // ---------------------------------------------------------------- recording

  Future<void> _startRecording() async {
    try {
      await _audio.startRecording();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start recording: $e')),
        );
      }
      return;
    }
    HapticFeedback.mediumImpact();
    _levels.clear();
    _levelSub = _audio.recordingLevels.listen((l) {
      if (!mounted) return;
      setState(() {
        _levels.add(l);
        if (_levels.length > 48) _levels.removeAt(0);
      });
    });
    _recordClock
      ..reset()
      ..start();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      if (_recordClock.elapsed.inSeconds >= widget.maxDurationSeconds) {
        _stopRecording();
      } else {
        setState(() {});
      }
    });
    _pulse.repeat();
    setState(() => _state = _NoteState.recording);
  }

  Future<void> _stopRecording() async {
    _ticker?.cancel();
    _recordClock.stop();
    await _levelSub?.cancel();
    _levelSub = null;
    _pulse.stop();
    HapticFeedback.mediumImpact();
    final data = await _audio.stopRecording();
    if (!mounted) return;
    setState(() {
      if (data != null && data.isNotEmpty) {
        _data = data;
        _changed = true;
        final parsed = AudioRecordingService.aacDuration(data);
        _length = parsed > Duration.zero ? parsed : _recordClock.elapsed;
        _state = _NoteState.recorded;
      } else {
        _state = _data != null ? _NoteState.recorded : _NoteState.ready;
      }
      _position = Duration.zero;
    });
  }

  Future<void> _recordAgain() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text('Record again?', style: TextStyle(color: _ink)),
        content: Text('This replaces your current voice note.',
            style: TextStyle(color: AppTheme.inkTextSoft)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Keep it', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Record again', style: TextStyle(color: _accent, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _stopPlayback();
    await _startRecording();
  }

  // ----------------------------------------------------------------- playback

  Future<void> _togglePlay() async {
    if (_data == null) return;
    if (_playing && !_paused) {
      await _audio.pausePlayback();
      _playClock.stop();
      setState(() => _paused = true);
      return;
    }
    if (_playing && _paused) {
      await _audio.resumePlayback();
      _playClock.start();
      setState(() => _paused = false);
      return;
    }
    await _audio.playAudio(_data!, whenFinished: () {
      if (mounted) _resetPlayback();
    });
    _playClock
      ..reset()
      ..start();
    _playTicker?.cancel();
    _playTicker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || !_playing) return;
      final t = _playClock.elapsed;
      setState(() => _position = (_length > Duration.zero && t > _length) ? _length : t);
    });
    setState(() {
      _playing = true;
      _paused = false;
      _position = Duration.zero;
    });
  }

  void _resetPlayback() {
    _playTicker?.cancel();
    _playTicker = null;
    _playClock
      ..stop()
      ..reset();
    setState(() {
      _playing = false;
      _paused = false;
      _position = Duration.zero;
    });
  }

  Future<void> _stopPlayback() async {
    await _audio.stopPlayback();
    if (mounted) _resetPlayback();
  }

  // ----------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        image: AppTheme.isNeon ? null : AppTheme.paperTextureFor(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: AppTheme.isNeon
            ? Border(top: BorderSide(color: AppTheme.primary.withValues(alpha: 0.5)))
            : null,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView( // short landscape screens
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _ink.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text('Voice note',
                  style: text.headlineMedium?.copyWith(color: _ink, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('Describe your drawing or how you feel.',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: AppTheme.inkTextSoft)),
              const SizedBox(height: 24),
              SizedBox(height: 92, child: Center(child: _display(text))),
              const SizedBox(height: 18),
              _mainButton(),
              const SizedBox(height: 10),
              Text(_buttonCaption,
                  style: text.bodyMedium?.copyWith(color: AppTheme.inkTextSoft)),
              const SizedBox(height: 22),
              _actions(),
            ],
          ),
        ),
        ),
      ),
    );
  }

  String get _buttonCaption => switch (_state) {
        _NoteState.ready => 'Tap to record',
        _NoteState.recording => 'Recording… tap to stop',
        _NoteState.recorded => _playing && !_paused ? 'Playing… tap to pause' : 'Tap to listen',
      };

  /// What sits above the button: hint, live level wave, or playback progress.
  Widget _display(TextTheme text) {
    switch (_state) {
      case _NoteState.ready:
        return Text('Up to ${widget.maxDurationSeconds ~/ 60} minutes',
            style: text.bodyMedium?.copyWith(color: AppTheme.inkTextMuted));
      case _NoteState.recording:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_fmt(_recordClock.elapsed),
                style: text.headlineLarge?.copyWith(
                    color: _accent, fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              width: double.infinity,
              child: CustomPaint(painter: _LevelsPainter(_levels, _accent)),
            ),
          ],
        );
      case _NoteState.recorded:
        final total = _length.inMilliseconds > 0 ? _length : const Duration(seconds: 1);
        final frac = (_position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${_fmt(_position)} / ${_fmt(_length)}',
                style: text.headlineLarge?.copyWith(
                    color: _ink, fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: frac,
                minHeight: 6,
                backgroundColor: _ink.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation(AppTheme.primary),
              ),
            ),
          ],
        );
    }
  }

  Widget _mainButton() {
    final (IconData icon, Color fill, VoidCallback onTap) = switch (_state) {
      _NoteState.ready => (Icons.mic_rounded, _accent, _startRecording),
      _NoteState.recording => (Icons.stop_rounded, _accent, _stopRecording),
      _NoteState.recorded => (
          _playing && !_paused ? Icons.pause_rounded : Icons.play_arrow_rounded,
          AppTheme.primary,
          _togglePlay
        ),
    };
    final onFill = AppTheme.isNeon && _state == _NoteState.recorded ? Colors.black : Colors.white;
    return SizedBox(
      width: 120,
      height: 120,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // pulsing ring while recording
          if (_state == _NoteState.recording)
            AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) {
                final t = _pulse.value;
                return Container(
                  width: 84 + 36 * t,
                  height: 84 + 36 * t,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _accent.withValues(alpha: 0.28 * (1 - t)),
                  ),
                );
              },
            ),
          Material(
            color: fill,
            shape: const CircleBorder(),
            elevation: 4,
            shadowColor: fill.withValues(alpha: 0.5),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 84,
                height: 84,
                child: Icon(icon, size: 44, color: onFill),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions() {
    final recorded = _state == _NoteState.recorded;
    return Row(
      children: [
        if (recorded)
          TextButton.icon(
            onPressed: _recordAgain,
            icon: Icon(Icons.mic_none_rounded, color: AppTheme.inkTextSoft),
            label: Text('Record again', style: TextStyle(color: AppTheme.inkTextSoft)),
          )
        else
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
        const Spacer(),
        if (recorded)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => Navigator.of(context).pop(_changed ? _data : null),
            child: Text(_changed ? 'Save note' : 'Done'),
          ),
      ],
    );
  }

  String _fmt(Duration d) {
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

/// Live input level as a row of rounded bars (newest on the right).
class _LevelsPainter extends CustomPainter {
  final List<double> levels;
  final Color color;
  _LevelsPainter(List<double> levels, this.color) : levels = List.of(levels);

  @override
  void paint(Canvas canvas, Size size) {
    const n = 48;
    final gap = size.width / n;
    final w = math.max(2.0, gap * 0.55);
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w;
    for (var i = 0; i < n; i++) {
      final li = levels.length - n + i;
      final l = li >= 0 ? levels[li] : 0.0;
      final h = math.max(w, size.height * (0.12 + 0.88 * l));
      final x = gap * (i + 0.5);
      paint.color = color.withValues(alpha: li >= 0 ? 0.9 : 0.25);
      canvas.drawLine(Offset(x, (size.height - h) / 2 + w / 2),
          Offset(x, (size.height + h) / 2 - w / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LevelsPainter old) => true;
}
