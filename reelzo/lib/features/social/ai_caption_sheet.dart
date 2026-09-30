import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';

/// AI caption generator — suggests captions from a topic + vibe.
class AiCaptionSheet extends StatefulWidget {
  const AiCaptionSheet({super.key});

  @override
  State<AiCaptionSheet> createState() => _AiCaptionSheetState();
}

class _AiCaptionSheetState extends State<AiCaptionSheet> {
  final _topic = TextEditingController();
  bool _generating = false;
  String _vibe = 'Fun';
  List<String> results = [];

  static const _vibes = ['Fun', 'Aesthetic', 'Motivational', 'Banglish', 'Poetic'];

  static const _templates = {
    'Fun': [
      'POV: {t} but make it iconic 😎✨',
      'Nobody: … Me: {t} 🤪 #vibes',
      'Warning: this {t} content may cause smiles 😄',
      'Main character energy, {t} edition 🎬',
    ],
    'Aesthetic': [
      'soft mornings, {t}, and quiet thoughts 🤍',
      'romanticizing {t} one frame at a time 🎞️',
      'somewhere between {t} and a daydream ☁️',
      'golden hour, {t}, and nothing else 🌇',
    ],
    'Motivational': [
      'Your only limit is you — {t} starts today 💪',
      'Small steps, big dreams: {t} edition 🚀',
      'Consistency beats talent. {t} every day 📈',
      'Start where you are. {t} will follow 🔥',
    ],
    'Banglish': [
      'Ekta din e shob hoye jabe — {t} 💪 #bangladesh',
      'Bhalo lagar ekta jinish: {t} ✨',
      'Ajker mood: {t} ar ek cup cha ☕',
      'Kotha hobe na, kaj dekhabe — {t} 🔥',
    ],
    'Poetic': [
      'In the hush of evening, {t} whispered back 🌙',
      'Some things, like {t}, need no translation.',
      'I collect moments — {t} was today\u2019s find.',
      'Let {t} be the pause between two heartbeats.',
    ],
  };

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  void _generate() {
    final topic = _topic.text.trim();
    if (topic.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Describe what your post is about first')));
      return;
    }
    setState(() {
      _generating = true;
      results = [];
    });
    Future.delayed(const Duration(milliseconds: 1100), () {
      if (!mounted) return;
      final pool = List<String>.from(_templates[_vibe] ?? _templates['Fun']!);
      pool.shuffle();
      setState(() {
        results = pool
            .take(3)
            .map((t) => t.replaceAll('{t}', topic))
            .toList();
        _generating = false;
      });
    });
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
                Text('AI caption generator',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ],
            ),
            const SizedBox(height: 4),
            Text('Describe your post — get caption ideas in your vibe.',
                style: const TextStyle(fontSize: 11.5, color: RzColors.textSecondary)),
            const SizedBox(height: 14),
            TextField(
              controller: _topic,
              maxLines: 2,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary, fontSize: 13.5),
              decoration: const InputDecoration(
                  hintText: 'e.g. rooftop sunset with friends'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _vibes.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final v = _vibes[i];
                  final active = v == _vibe;
                  return GestureDetector(
                    onTap: () => setState(() => _vibe = v),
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
              onTap: _generating ? null : _generate,
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: _generating
                    ? const SizedBox(
                        width: 19,
                        height: 19,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.2, color: Colors.white))
                    : const Text('✨ Generate captions',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800)),
              ),
            ),
            for (final r in results) ...[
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
