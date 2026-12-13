import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../services/audio_recording_service.dart';
import 'audio_record_dialog.dart';
import 'hsl_color_picker.dart' show panelConstraints;

/// A drawing's voice notes: with none yet, records one straight away;
/// otherwise lists them (play, delete, record another). Returns the new
/// list, or null if nothing changed.
Future<List<Uint8List>?> editVoiceNotes(BuildContext context, List<Uint8List> notes) async {
  if (notes.isEmpty) {
    final note = await showVoiceNoteSheet(context);
    return note == null ? null : [note];
  }
  return showVoiceNotesSheet(context, notes);
}

/// Lists [notes] to play; with [editable], also to delete and add to.
/// Returns the changed list, or null if unchanged.
Future<List<Uint8List>?> showVoiceNotesSheet(BuildContext context, List<Uint8List> notes, {bool editable = true}) {
  return showModalBottomSheet<List<Uint8List>?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: panelConstraints(context),
    builder: (_) => VoiceNotesSheet(notes: notes, editable: editable),
  );
}

class VoiceNotesSheet extends StatefulWidget {
  final List<Uint8List> notes;
  final bool editable;
  const VoiceNotesSheet({super.key, required this.notes, this.editable = true});

  @override
  State<VoiceNotesSheet> createState() => _VoiceNotesSheetState();
}

class _VoiceNotesSheetState extends State<VoiceNotesSheet> {
  late final List<Uint8List> _notes = List.of(widget.notes);
  bool _changed = false;
  int? _playing;
  final _audio = AudioRecordingService();

  @override
  void dispose() {
    if (_playing != null) _audio.stopPlayback();
    super.dispose();
  }

  Future<void> _toggle(int i) async {
    if (_playing == i) {
      await _audio.stopPlayback();
      if (mounted) setState(() => _playing = null);
      return;
    }
    if (_playing != null) await _audio.stopPlayback();
    setState(() => _playing = i);
    await _audio.playAudio(_notes[i], whenFinished: () {
      if (mounted && _playing == i) setState(() => _playing = null);
    });
  }

  Future<void> _delete(int i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete note ${i + 1}?', style: TextStyle(color: AppTheme.inkText)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Delete', style: TextStyle(color: AppTheme.accent))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (_playing != null) await _audio.stopPlayback();
    setState(() {
      _playing = null;
      _notes.removeAt(i);
      _changed = true;
    });
  }

  Future<void> _add() async {
    if (_playing != null) {
      await _audio.stopPlayback();
      setState(() => _playing = null);
    }
    if (!mounted) return;
    final note = await showVoiceNoteSheet(context);
    if (note != null && mounted) {
      setState(() {
        _notes.add(note);
        _changed = true;
      });
    }
  }

  String _fmt(Duration d) {
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ink = AppTheme.inkText;
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        image: AppTheme.isNeon ? null : AppTheme.paperTextureFor(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: AppTheme.isNeon ? Border(top: BorderSide(color: AppTheme.primary.withValues(alpha: 0.5))) : null,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration:
                        BoxDecoration(color: ink.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Voice notes',
                    textAlign: TextAlign.center,
                    style: text.headlineMedium?.copyWith(color: ink, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                for (var i = 0; i < _notes.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: AppTheme.isNeon ? Colors.black : Colors.white,
                          ),
                          tooltip: _playing == i ? 'Stop' : 'Play',
                          icon: Icon(_playing == i ? Icons.stop_rounded : Icons.play_arrow_rounded),
                          onPressed: () => _toggle(i),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text('Note ${i + 1}', style: text.titleMedium?.copyWith(color: ink)),
                        ),
                        Text(_fmt(AudioRecordingService.aacDuration(_notes[i])),
                            style: text.bodyMedium?.copyWith(
                                color: AppTheme.inkTextSoft, fontFeatures: const [FontFeature.tabularFigures()])),
                        if (widget.editable)
                          IconButton(
                            tooltip: 'Delete',
                            icon: Icon(Icons.delete_outline, color: AppTheme.inkTextSoft),
                            onPressed: () => _delete(i),
                          ),
                      ],
                    ),
                  ),
                if (_notes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('No voice notes',
                        textAlign: TextAlign.center, style: TextStyle(color: AppTheme.inkTextMuted)),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: widget.editable ? WrapAlignment.spaceBetween : WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 8,
                  children: [
                    if (widget.editable)
                      TextButton.icon(
                        onPressed: _add,
                        icon: Icon(Icons.mic_none_rounded, color: AppTheme.accent),
                        label: Text('Record another', style: TextStyle(color: AppTheme.inkText)),
                      ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => Navigator.of(context).pop(_changed ? _notes : null),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
