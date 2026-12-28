import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/session_record.dart';

/// An assessment of one or more reports: Gemini's when a key is set and it answers, otherwise the app's own rules
/// (user, 15 Nov 2026). Only the reports' summary numbers are sent (SessionRecord.summaryForAi), never raw data.
class Assessment {
  final String text;
  final String source; // "Gemini (model)" or "BreathSense (rules)"
  final String? note; // Why the rules were used, when Gemini was wanted
  const Assessment(this.text, this.source, {this.note});
}

class AssessmentService {
  static const _keyPref = 'gemini_api_key';
  static const _modelPref = 'gemini_model';
  static const _base = 'https://generativelanguage.googleapis.com/v1beta';

  static Future<String?> apiKey() async {
    final k = (await SharedPreferences.getInstance()).getString(_keyPref);
    return (k == null || k.trim().isEmpty) ? null : k.trim();
  }

  static Future<void> setApiKey(String? key) async {
    final p = await SharedPreferences.getInstance();
    if (key == null || key.trim().isEmpty) {
      await p.remove(_keyPref);
    } else {
      await p.setString(_keyPref, key.trim());
    }
    await p.remove(_modelPref); // Pick the model again with the new key
  }

  /// reports: oldest first
  static Future<Assessment> assess(List<SessionRecord> reports) async {
    final key = await apiKey();
    if (key == null) return Assessment(rules(reports), 'BreathSense (rules)');
    try {
      final model = await _model(key);
      final text = await _gemini(key, model, reports);
      return Assessment(text, 'Gemini ($model)');
    } catch (e) {
      return Assessment(rules(reports), 'BreathSense (rules)', note: 'Gemini unavailable ($e); the app\'s own assessment instead.');
    }
  }

  /// The newest Flash model the key can use for text (model names change often, so ask rather than hard-code)
  static Future<String> _model(String key) async {
    final p = await SharedPreferences.getInstance();
    final cached = p.getString(_modelPref);
    if (cached != null) return cached;
    final r = await http.get(_uri('models?pageSize=200', key)).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw 'model list HTTP ${r.statusCode}';
    final models = ((jsonDecode(r.body)['models'] as List?) ?? []).cast<Map<String, dynamic>>();
    final usable = models.where((m) {
      final name = (m['name'] as String? ?? '');
      final methods = ((m['supportedGenerationMethods'] as List?) ?? []).cast<String>();
      return methods.contains('generateContent') && name.contains('flash') && !name.contains('image') &&
          !name.contains('tts') && !name.contains('audio') && !name.contains('live') && !name.contains('thinking');
    }).map((m) => (m['name'] as String).replaceFirst('models/', '')).toList();
    if (usable.isEmpty) throw 'no Flash model offered';
    double version(String n) => double.tryParse(RegExp(r'(\d+(\.\d+)?)').firstMatch(n)?.group(1) ?? '0') ?? 0;
    int rank(String n) => (n.contains('preview') || n.contains('exp') ? 0 : 2) + (n.contains('lite') ? 0 : 1);
    usable.sort((a, b) {
      final v = version(b).compareTo(version(a));
      return v != 0 ? v : rank(b).compareTo(rank(a));
    });
    // The newest isn't always quick (15 Nov 2026: one took minutes to answer): keep the first that answers a tiny
    // request promptly
    for (final m in usable.take(5)) {
      try {
        final t = await http
            .post(_uri('models/$m:generateContent', key),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'contents': [
                    {
                      'parts': [
                        {'text': 'Reply with: ok'}
                      ]
                    }
                  ]
                }))
            .timeout(const Duration(seconds: 20));
        if (t.statusCode == 200) {
          await p.setString(_modelPref, m);
          return m;
        }
      } catch (_) {
        // Too slow or refused: try the next
      }
    }
    throw 'no Flash model answered';
  }

  /// The key goes in the address (?key=): the newer "AQ." keys were checked working that way
  static Uri _uri(String path, String key) => Uri.parse('$_base/$path${path.contains('?') ? '&' : '?'}key=$key');

  static const _system = '''You are a calm, practical wellbeing coach reviewing data from BreathSense, a pair of
biofeedback glasses. Heart rate and HRV (RMSSD) come from an optical pulse sensor behind the ear (moderately
accurate at rest, noisier with movement). Breathing comes from a thermistor at the nostril. Stress (0-100) mixes a
heart rate rise over the wearer's learned resting rate, low HRV and breathing patterns. Heart-breath coherence
(0-100) is how strongly heart rate rises and falls with the breath; it is highest with slow, even breathing near
6 breaths a minute. Blood oxygen is an uncalibrated estimate from the same sensor, read every 2 minutes. Breath-hold
warnings fire after a few seconds without breathing; shallow-breathing warnings after ~45 s of breaths under half the
wearer's usual depth. Write for the wearer, in plain British English, about 200-300 words: a one-line overview; what
changed across the reports (or what stands out in one report), with the numbers; what is going well; one or two
specific things to try. Do not diagnose or give medical advice; if blood oxygen estimates are below 92 or heart rate
is unusually high at rest, suggest checking with a proper device or a clinician. No markdown headings; short
paragraphs or simple dashes.''';

  static Future<String> _gemini(String key, String model, List<SessionRecord> reports) async {
    final body = {
      'systemInstruction': {
        'parts': [
          {'text': _system}
        ]
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {
              'text': 'Assess ${reports.length == 1 ? 'this session' : 'these ${reports.length} sessions (oldest first)'}:\n'
                  '${const JsonEncoder.withIndent(' ').convert(reports.map((r) => r.summaryForAi()).toList())}'
            }
          ]
        }
      ],
      'generationConfig': {'temperature': 0.4, 'maxOutputTokens': 4096},   // Room for the model's thinking too
    };
    final r = await http
        .post(_uri('models/$model:generateContent', key),
            headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
        .timeout(const Duration(seconds: 90));
    if (r.statusCode != 200) {
      if (r.statusCode == 404) (await SharedPreferences.getInstance()).remove(_modelPref); // Pick again next time
      throw 'HTTP ${r.statusCode}';
    }
    final parts = (((jsonDecode(r.body)['candidates'] as List?)?.first?['content']?['parts']) as List?) ?? [];
    final text = parts.where((p) => p['thought'] != true).map((p) => p['text'] ?? '').join().trim();
    if (text.isEmpty) throw 'empty answer';
    return text;
  }

  // ---------------------------------------------------------------- weekly / monthly journey (THERAPY_PROPOSAL.md 5.1)
  static const _journeySystem = '''You are a calm, practical wellbeing coach reviewing a week or a month of data from
BreathSense, biofeedback glasses worn through the day. Each day is split into morning, afternoon and evening. Per part:
worn minutes; stress_load 0-100 measured against the wearer's OWN scale (0 = their usual calm, 100 = their usual high),
over still minutes when not talking; minutes calm / raised / high; stress episodes (3+ minutes raised) and recovery_min
(minutes from an episode's peak back to calm); resting heart rate when still; HRV (RMSSD, ms) in calm minutes;
heart-breath coherence; calm breathing rate (breaths/min) and the share of breathing under 10/min; out-breath length;
breath holds and sighs per hour; pacer prompts (gentle light cues to slow the breath) and how many were followed; calm
sessions and how many lowered heart rate or raised HRV. Each day may have a 60 s morning still check (HRV, heart rate)
and optional tags (sleep, caffeine, alcohol, exercise). "baseline" holds the wearer's diagnosis values.
Write for the wearer in plain British English, 200-300 words: one-line overview; which parts of the day and which
weekdays were hardest, and any pattern with the tags, with the numbers; what is improving against their baseline; one or
two small, concrete things to try. Every statement must come from a number in the data; say so when wear was too short to
judge. Do not diagnose or give medical or medication advice; if resting heart rate or HRV stay well outside the wearer's
own baseline for many days, suggest checking with a GP. No markdown headings; short paragraphs or simple dashes.''';

  /// kind: 'week' or 'month'. data: the summary sent (shown beside the answer so every claim can be checked)
  static Future<Assessment> assessJourney(String kind, Map<String, Object?> data) async {
    final key = await apiKey();
    if (key == null) return Assessment(journeyRules(data), 'BreathSense (rules)');
    try {
      final model = await _model(key);
      final body = {
        'systemInstruction': {
          'parts': [
            {'text': _journeySystem}
          ]
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': 'Assess this $kind:\n${const JsonEncoder.withIndent(' ').convert(data)}'}
            ]
          }
        ],
        'generationConfig': {'temperature': 0.4, 'maxOutputTokens': 4096},
      };
      final r = await http
          .post(_uri('models/$model:generateContent', key), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 90));
      if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
      final parts = (((jsonDecode(r.body)['candidates'] as List?)?.first?['content']?['parts']) as List?) ?? [];
      final text = parts.where((p) => p['thought'] != true).map((p) => p['text'] ?? '').join().trim();
      if (text.isEmpty) throw 'empty answer';
      return Assessment(text, 'Gemini ($model)');
    } catch (e) {
      return Assessment(journeyRules(data), 'BreathSense (rules)', note: 'Gemini unavailable ($e); the app\'s own assessment instead.');
    }
  }

  /// The app's own weekly / monthly findings from the same summary
  static String journeyRules(Map<String, Object?> data) {
    final days = ((data['days'] as List?) ?? []).cast<Map<String, Object?>>();
    if (days.isEmpty) return 'No days with enough wear in this period.';
    final byPart = <String, List<num>>{};
    final byDay = <String, List<num>>{};
    var episodes = 0, prompts = 0, followed = 0, sessions = 0, worked = 0;
    for (final d in days) {
      for (final p in ((d['parts'] as List?) ?? []).cast<Map<String, Object?>>()) {
        final load = p['stress_load'] as num?;
        if (load != null && p['note'] == null) {
          byPart.putIfAbsent(p['part'] as String, () => []).add(load);
          byDay.putIfAbsent(d['weekday'] as String, () => []).add(load);
        }
        episodes += (p['episodes'] as int?) ?? 0;
        prompts += (p['pacer_prompts'] as int?) ?? 0;
        followed += (p['pacer_followed'] as int?) ?? 0;
        sessions += (p['calm_sessions'] as int?) ?? 0;
        worked += (p['calm_sessions_worked'] as int?) ?? 0;
      }
    }
    double avg(List<num> v) => v.reduce((a, b) => a + b) / v.length;
    final out = <String>['${days.length} days with wear.'];
    if (byPart.isNotEmpty) {
      final parts = byPart.entries.toList()..sort((a, b) => avg(b.value).compareTo(avg(a.value)));
      out.add('Hardest part of the day: ${parts.first.key} (stress load ${avg(parts.first.value).round()} of 100 on your '
          'own scale); easiest: ${parts.last.key} (${avg(parts.last.value).round()}).');
    }
    if (byDay.length >= 3) {
      final ds = byDay.entries.toList()..sort((a, b) => avg(b.value).compareTo(avg(a.value)));
      out.add('Hardest day: ${ds.first.key} (${avg(ds.first.value).round()}).');
    }
    out.add('$episodes stress episodes; $sessions calm sessions, $worked of them lowered heart rate or raised HRV.');
    if (prompts > 0) out.add('$prompts pacer prompts, $followed followed.');
    out.add('Try: a calming session at the start of your hardest part of the day, and the morning check '
        'each day so the HRV trend means something.');
    return out.join('\n');
  }

  // ---------------------------------------------------------------- the app's own assessment
  /// Plain-English findings from the numbers: for one report its ranges, for several the trends (first half of the
  /// period against the second).
  static String rules(List<SessionRecord> reports) {
    if (reports.isEmpty) return 'No reports in this period.';
    final out = <String>[];
    if (reports.length == 1) {
      final r = reports.first;
      out.add('Session of ${_mins(r.duration)} on ${_date(r.start)}.');
      out.addAll(_single(r));
    } else {
      final mid = reports.length ~/ 2;
      final a = reports.sublist(0, mid), b = reports.sublist(mid);
      out.add('${reports.length} sessions from ${_date(reports.first.start)} to ${_date(reports.last.start)}, '
          '${_mins(reports.fold(Duration.zero, (d, r) => d + r.duration))} in all. Earlier half against later half:');
      out.addAll(_trend('Heart rate', a, b, (r) => r.bpm.mean, 'bpm', 2, lowerIsBetter: true));
      out.addAll(_trend('HRV', a, b, (r) => r.hrv.mean, 'ms', 4, lowerIsBetter: false));
      out.addAll(_trend('Breathing rate', a, b, (r) => r.breathRate.mean, 'breaths/min', 1, lowerIsBetter: true));
      out.addAll(_trend('Stress', a, b, (r) => r.stress.mean, 'of 100', 5, lowerIsBetter: true));
      out.addAll(_trend('Heart and breath in step', a, b, (r) => r.coherence.mean, 'of 100', 5, lowerIsBetter: false));
      out.addAll(_trend('Blood oxygen (estimate)', a, b, (r) => r.spo2.mean, '%', 1, lowerIsBetter: false));
      double perHour(List<SessionRecord> l) {
        final h = l.fold(0.0, (s, r) => s + r.duration.inSeconds / 3600);
        return h <= 0 ? 0 : l.fold(0, (s, r) => s + r.holdWarnings) / h;
      }
      final ha = perHour(a), hb = perHour(b);
      if (ha + hb > 0) {
        out.add('- Breath-hold warnings: ${ha.toStringAsFixed(1)} an hour earlier, ${hb.toStringAsFixed(1)} later'
            '${hb < ha ? ' (fewer: good)' : hb > ha ? ' (more: worth noticing when you hold your breath)' : ''}.');
      }
    }
    final lowO2 = reports.where((r) => (r.spo2.min ?? 100) < 92);
    out.add('');
    if (lowO2.isNotEmpty) {
      out.add('Some blood oxygen estimates were under 92%. They are uncalibrated, so check with a fingertip oximeter '
          'before reading anything into them.');
    }
    out.add('To try: a few minutes of slow, even breathing (about 5 seconds in, 5 out) raises heart and breath '
        'coherence and usually lowers stress.');
    return out.join('\n');
  }

  static List<String> _single(SessionRecord r) {
    final out = <String>[];
    if (r.bpm.known) {
      out.add('- Heart rate averaged ${r.bpm.mean!.round()} bpm (${r.bpm.min!.round()}-${r.bpm.max!.round()})'
          '${r.hrv.known ? ', HRV ${r.hrv.mean!.round()} ms' : ''}.');
    } else {
      out.add('- No heart readings: check the sensor touches the skin behind the ear.');
    }
    if (r.breathRate.known) {
      final br = r.breathRate.mean!;
      out.add('- Breathing averaged ${br.toStringAsFixed(1)} breaths a minute'
          '${br <= 10 ? ': slow and settled' : br <= 16 ? ': a normal resting pace' : ': on the quick side'}.');
    } else {
      out.add('- No breathing readings: check the nose pad\'s sensor sits at the nostril.');
    }
    if (r.stress.known && r.calmShare >= 0) {
      out.add('- Stress averaged ${r.stress.mean!.round()} of 100: calm ${(r.calmShare * 100).round()}% of the time, '
          'tense ${(r.tenseShare * 100).round()}%.');
    }
    if (r.coherence.known && r.inStepShare >= 0) {
      out.add('- Heart and breath were in step ${(r.inStepShare * 100).round()}% of the time '
          '(average ${r.coherence.mean!.round()} of 100).');
    }
    if (r.spo2.known) {
      out.add('- Blood oxygen estimates averaged ${r.spo2.mean!.round()}% (lowest ${r.spo2.min!.round()}%).');
    }
    if (r.holdWarnings + r.shallowWarnings > 0) {
      out.add('- Warnings: ${r.holdWarnings} breath hold${r.holdWarnings == 1 ? '' : 's'}, '
          '${r.shallowWarnings} spell${r.shallowWarnings == 1 ? '' : 's'} of shallow breathing.');
    }
    return out;
  }

  static List<String> _trend(String name, List<SessionRecord> a, List<SessionRecord> b, double? Function(SessionRecord) f,
      String unit, double step, {required bool lowerIsBetter}) {
    double? avg(List<SessionRecord> l) {
      final v = l.map(f).whereType<double>().toList();
      return v.isEmpty ? null : v.reduce((x, y) => x + y) / v.length;
    }
    final x = avg(a), y = avg(b);
    if (x == null || y == null) return [];
    final d = y - x;
    String fmt(double v) => v.abs() >= 10 ? v.round().toString() : v.toStringAsFixed(1);
    final word = d.abs() < step ? 'steady' : ((d < 0) == lowerIsBetter ? 'better' : 'worse');
    return ['- $name: ${fmt(x)} to ${fmt(y)} $unit ($word).'];
  }

  static String _mins(Duration d) => d.inMinutes >= 60 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes} min';
  static String _date(DateTime t) => '${t.day}/${t.month}/${t.year}';
}
