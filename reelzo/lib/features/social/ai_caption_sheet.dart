import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';

/// Smart caption ideas — a genuinely useful LOCAL generator. Every idea is
/// built from the user's own input (typed words + #hashtags), runs fully
/// on-device (no server, no "AI" claims), and Regenerate cycles through a
/// deterministically-rotated template pool so every press gives fresh,
/// different output.
class AiCaptionSheet extends StatefulWidget {
  const AiCaptionSheet({super.key});

  @override
  State<AiCaptionSheet> createState() => _AiCaptionSheetState();
}

class _AiCaptionSheetState extends State<AiCaptionSheet> {
  final _topic = TextEditingController();
  String _mood = 'Fun';
  int _regen = 0; // Regenerate counter — the rotation seed
  List<String> _results = [];

  static const _moods = [
    'Bold', 'Fun', 'Attitude', 'Travel', 'Music', 'Fitness',
    'Aesthetic', 'Banglish',
  ];

  /// Placeholders: {t} = full topic, {k} = a keyword from the input,
  /// {h} = hashtags derived from the input. ~5 per mood — Regenerate
  /// rotates the window so combinations genuinely change.
  static const _templates = {
    'Bold': [
      'Built different. Built for {t}. {h} 💥',
      'Big moves only — {t} is just the start. {h} 🔥',
      'I don\u2019t wait for moments. I make them: {t}. {h} ⚡',
      'Louder than doubt: {t}. {h} 🏆',
      'Risked it for {k} — worth every second. {h} 💪',
    ],
    'Fun': [
      'POV: {t} but make it iconic 😎✨ {h}',
      'Nobody: … Me: {t} 🤪 {h}',
      'Warning: this {k} content may cause smiles 😄 {h}',
      'Main character energy, {k} edition 🎬 {h}',
      'Plot twist — {t} was the best idea all week 🎉 {h}',
    ],
    'Attitude': [
      'Not for everyone. That\u2019s the point. {t} 💅 {h}',
      'My {k}, my rules. {h} 😏',
      'Catch me doing {t} — again. {h} 🖤',
      'Level: unbothered. Subject: {k}. {h} ✨',
      'They watched. I did {t} anyway. {h} 😎',
    ],
    'Travel': [
      'Collecting places, keeping {k}. 🧭 {h}',
      '{t} — stamped, saved, unforgettable. ✈️ {h}',
      'Somewhere between here and {k}. 🌍 {h}',
      'New pin dropped: {t}. 📍 {h}',
      'Passport full, heart fuller — {t}. 🌅 {h}',
    ],
    'Music': [
      '{k} on repeat, {t} on loop. 🎧 {h}',
      'This is what {t} sounds like. 🎶 {h}',
      'Found the soundtrack for {k} days. 🎵 {h}',
      'Turn it up — {t} deserves a chorus. 🔊 {h}',
      'Late nights, {k} beats. 🌙 {h}',
    ],
    'Fitness': [
      'Rep by rep: {t}. 💪 {h}',
      'Sweat now, shine later — {k} season. 🏋️ {h}',
      'No shortcuts, just {t}. 🔥 {h}',
      'PR energy: {k}. 🥇 {h}',
      'Stronger than yesterday, hungry for {t}. ⚡ {h}',
    ],
    'Aesthetic': [
      'soft mornings, {k}, and quiet thoughts 🤍 {h}',
      'romanticizing {t} one frame at a time 🎞️ {h}',
      'somewhere between {k} and a daydream ☁️ {h}',
      'golden hour, {t}, and nothing else 🌇 {h}',
    ],
    'Banglish': [
      'Ekta din e shob hoye jabe — {t} 💪 {h}',
      'Bhalo lagar ekta jinish: {k} ✨ {h}',
      'Ajker mood: {t} ar ek cup cha ☕ {h}',
      'Kotha hobe na, kaj dekhabe — {k} 🔥 {h}',
    ],
  };

  /// Words the caption-builder ignores when picking keywords.
  static const _stop = {
    'the', 'and', 'with', 'for', 'from', 'this', 'that', 'have', 'has',
    'was', 'but', 'our', 'your', 'you', 'just', 'some', 'new', 'very',
    'about', 'into', 'over', 'under', 'out', 'when', 'what', 'who', 'how',
    'why', 'get', 'got', 'one', 'two', 'her', 'his', 'she', 'him', 'they',
    'them', 'then', 'than', 'there', 'here', 'where', 'will', 'would',
    'are', 'its', "it's", 'not', 'all', 'any', 'can', 'did', 'does',
  };

  /// Pulls the user's OWN words + #tags out of the seed — the generated
  /// captions genuinely incorporate them instead of a generic topic.
  List<String> _keywords(String topic) {
    return topic
        .toLowerCase()
        .replaceAll(RegExp(r'#\w+'), ' ')
        .replaceAll(RegExp(r"[^a-z0-9\s']"), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 3 && !_stop.contains(w))
        .toSet()
        .toList();
  }

  /// Typed #tags stay verbatim; keywords become camel-ish tags (#sunset).
  List<String> _hashtags(String topic, List<String> kws) {
    final typed = RegExp(r'#\w+')
        .allMatches(topic)
        .map((m) => m.group(0)!)
        .toList();
    final derived = [for (final k in kws.take(2)) '#$k'];
    return [...typed, ...derived];
  }

  String _render(String template, String topic, List<String> kws,
      List<String> tags, int seed) {
    final kw = kws.isEmpty ? topic : kws[seed % kws.length];
    final tagStr = tags.take(3).join(' ');
    return template
        .replaceAll('{t}', topic)
        .replaceAll('{k}', kw)
        .replaceAll('{h}', tagStr)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void _generate() {
    final topic = _topic.text.trim();
    if (topic.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Describe what your post is about first')));
      return;
    }
    final kws = _keywords(topic);
    final tags = _hashtags(topic, kws);
    final pool = _templates[_mood] ?? _templates['Fun']!;
    final n = pool.length;
    setState(() {
      // Rotation seed: every Regenerate slides the template window AND
      // rotates the keyword pick → genuinely different output each press.
      _results = [
        for (var i = 0; i < 3; i++)
          _render(
            pool[(_regen * 3 + i) % n],
            topic,
            kws,
            tags,
            _regen * 2 + i,
          )
      ];
      _regen++;
    });
  }

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: RzColors.accent, size: 19),
                SizedBox(width: 8),
                Text('Smart caption ideas',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
                'Built on-device from your own words — pick a mood, then '
                'regenerate for fresh ideas.',
                style:
                    TextStyle(fontSize: 11.5, color: RzColors.textSecondary)),
            const SizedBox(height: 14),
            TextField(
              controller: _topic,
              maxLines: 2,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary, fontSize: 13.5),
              decoration: const InputDecoration(
                  hintText: 'e.g. rooftop sunset with friends #goldenhour'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _moods.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final v = _moods[i];
                  final active = v == _mood;
                  return GestureDetector(
                    onTap: () => setState(() {
                      _mood = v;
                      if (_results.isNotEmpty) _generate();
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: active ? RzColors.brandGradient : null,
                        color: active ? null : RzColors.surface,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Text(v,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: active ? Colors.white : RzColors.textPrimary)),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            GestureDetector(
              onTap: _generate,
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                    _results.isEmpty
                        ? '✨ Get caption ideas'
                        : '↻ Regenerate ideas',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800)),
              ),
            ),
            for (final r in _results) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: RzColors.surface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: RzColors.stroke),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(r,
                          style: const TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: RzColors.textPrimary)),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => Navigator.pop(context, r),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(
                          color: RzColors.brandViolet.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: const Text('Use',
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: RzColors.accent)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
