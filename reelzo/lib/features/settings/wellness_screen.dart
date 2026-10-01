import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/router/app_router.dart';
import '../../data/demo/demo_data.dart';
import '../../providers/settings_providers.dart';

/// Wellness — quiet mode, daily limit, break/sleep reminders, REAL session
/// chart (computed from the activity log), breathing exercise and pause.
///
/// quietModeProvider / dailyLimitProvider live here and are persisted via
/// SharedPreferences ('s_quietMode' / 's_dailyLimitMin').
final quietModeProvider = StateProvider<bool>((ref) => false);
final dailyLimitProvider = StateProvider<int>((ref) => 90); // minutes
final breakReminderProvider = StateProvider<bool>((ref) => false);
final sleepReminderProvider = StateProvider<bool>((ref) => false);

class WellnessScreen extends ConsumerStatefulWidget {
  const WellnessScreen({super.key});

  @override
  ConsumerState<WellnessScreen> createState() => _WellnessScreenState();
}

class _WellnessScreenState extends ConsumerState<WellnessScreen> {
  @override
  void initState() {
    super.initState();
    _restorePrefs();
  }

  /// Preload the persisted wellness prefs so switches/slider reflect them.
  Future<void> _restorePrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      ref.read(quietModeProvider.notifier).state =
          p.getBool('s_quietMode') ?? false;
      ref.read(dailyLimitProvider.notifier).state =
          p.getInt('s_dailyLimitMin') ?? 90;
      ref.read(breakReminderProvider.notifier).state =
          p.getBool('s_breakReminder') ?? false;
      ref.read(sleepReminderProvider.notifier).state =
          p.getBool('s_sleepReminder') ?? false;
    } catch (_) {}
  }

  Future<void> _persist(String key, Object value) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (value is bool) await p.setBool(key, value);
      if (value is int) await p.setInt(key, value);
    } catch (_) {}
  }

  /// Sessions per weekday (Mon..Sun) for the last 7 days — computed from
  /// the REAL activity log. Sessions, not minutes: the app cannot measure
  /// wall-clock screen time, so we don't pretend it can.
  List<int> _sessionsThisWeek() {
    final now = DateTime.now();
    final perDay = List<int>.filled(7, 0); // index 0 = Monday
    for (final e in DemoData.I.activityLog) {
      final at = DateTime.tryParse('${e['at'] ?? ''}');
      if (at == null) continue;
      final diff = DateTime(now.year, now.month, now.day)
          .difference(DateTime(at.year, at.month, at.day))
          .inDays;
      if (diff < 0 || diff > 6) continue;
      perDay[(at.weekday - 1) % 7]++;
    }
    return perDay;
  }

  void _openBreathe() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black87,
      builder: (_) => const _BreathingSheet(),
    );
  }

  Future<void> _pauseDialog() async {
    final mins = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Pause FLAREX KING for…'),
        children: [
          for (final (m, label) in [
            (60, '1 hour'),
            (480, '8 hours'),
            (1440, '24 hours'),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, m),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w600)),
              ),
            ),
        ],
      ),
    );
    if (mins != null) {
      ref.read(pauseFeedsProvider.notifier).pauseFor(mins);
      if (mounted) {
        snackbar(context,
            'Feeds paused — they come back in ${mins == 60 ? '1 hour' : mins == 480 ? '8 hours' : '24 hours'} 🌙');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final quiet = ref.watch(quietModeProvider);
    final limit = ref.watch(dailyLimitProvider);
    final breakReminder = ref.watch(breakReminderProvider);
    final sleepReminder = ref.watch(sleepReminderProvider);
    final paused = ref.watch(pauseFeedsProvider);

    final usage = _sessionsThisWeek();
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final todayIdx = (DateTime.now().weekday - 1) % 7;
    final maxDay = usage.reduce((a, b) => a > b ? a : b);
    final weekTotal = usage.fold<int>(0, (a, b) => a + b);
    final todayCount = usage[todayIdx];

    return Scaffold(
      appBar: AppBar(title: const Text('Your activity')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // Sessions card
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: RzColors.brandTint(0.09),
              borderRadius: BorderRadius.circular(RzTheme.rXl),
              border: Border.all(color: RzColors.stroke),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.schedule_rounded,
                        size: 18, color: RzColors.accent),
                    SizedBox(width: 8),
                    Text('Sessions this week',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: RzColors.textPrimary)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Counted from your real in-app actions — '
                  '$weekTotal logged in the last 7 days',
                  style: const TextStyle(
                      fontSize: 11, color: RzColors.textTertiary),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Column(
                          children: [
                            Text('${usage[i]}',
                                style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: i == todayIdx
                                        ? FontWeight.w900
                                        : FontWeight.w500,
                                    color: i == todayIdx
                                        ? RzColors.accent
                                        : RzColors.textTertiary)),
                            const SizedBox(height: 4),
                            Container(
                              height: maxDay == 0
                                  ? 4
                                  : (usage[i] / maxDay * 90)
                                      .clamp(4.0, 94.0),
                              width: 16,
                              decoration: BoxDecoration(
                                gradient: i == todayIdx
                                    ? RzColors.brandGradient
                                    : null,
                                color: i == todayIdx
                                    ? null
                                    : RzColors.textTertiary
                                        .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(days[i],
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: i == todayIdx
                                        ? FontWeight.w900
                                        : FontWeight.w500,
                                    color: i == todayIdx
                                        ? RzColors.accent
                                        : RzColors.textTertiary)),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                    'Today: $todayCount sessions logged · daily limit ${limit}m',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: RzColors.textSecondary)),
              ],
            ),
          ),

          const _Group('Balance your day'),
          _WellSwitch(
            icon: Icons.dark_mode_outlined,
            label: 'Quiet mode',
            sub: 'Mutes all notifications during your sleep hours (11 PM – 7 AM)',
            value: quiet,
            onChanged: (v) {
              ref.read(quietModeProvider.notifier).state = v;
              _persist('s_quietMode', v);
            },
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined,
                size: 22, color: RzColors.textPrimary),
            title: const Text('Daily time limit'),
            subtitle: const Text(
                'A reminder appears when you reach it'),
            trailing: SizedBox(
              width: 110,
              child: Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: limit.toDouble(),
                      min: 15,
                      max: 240,
                      divisions: 15,
                      activeColor: RzColors.accent,
                      onChanged: (v) {
                        ref.read(dailyLimitProvider.notifier).state =
                            v.round();
                        _persist('s_dailyLimitMin', v.round());
                      },
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    child: Text('${limit}m',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: RzColors.accent)),
                  ),
                ],
              ),
            ),
          ),
          _WellSwitch(
            icon: Icons.self_improvement_rounded,
            label: 'Take a break reminder',
            sub: 'Nudges you after 30 minutes of scrolling',
            value: breakReminder,
            onChanged: (v) {
              ref.read(breakReminderProvider.notifier).state = v;
              _persist('s_breakReminder', v);
            },
          ),
          _WellSwitch(
            icon: Icons.bedtime_outlined,
            label: 'Sleep reminder',
            sub: 'Wind-down notification at 11:30 PM',
            value: sleepReminder,
            onChanged: (v) {
              ref.read(sleepReminderProvider.notifier).state = v;
              _persist('s_sleepReminder', v);
            },
          ),

          const _Group('Take a break now'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _BreathCard(
                  icon: Icons.spa_rounded,
                  label: 'Breathe',
                  sub: '1-min calm exercise',
                  onTap: _openBreathe,
                ),
                const SizedBox(width: 12),
                _BreathCard(
                  icon: paused
                      ? Icons.play_circle_outline_rounded
                      : Icons.pause_circle_outline_rounded,
                  label: paused ? 'Resume FLAREX KING' : 'Pause FLAREX KING',
                  sub: paused
                      ? 'Feeds are hidden — tap to resume'
                      : 'Hide feeds for 1h / 8h / 24h',
                  onTap: () {
                    if (paused) {
                      ref.read(pauseFeedsProvider.notifier).set(false);
                      snackbar(context, 'Welcome back — feeds resumed ✨');
                    } else {
                      _pauseDialog();
                    }
                  },
                ),
              ],
            ),
          ),

          const _Group('Digital wellbeing report'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: RzColors.stroke),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.schedule_rounded,
                          size: 17, color: RzColors.info),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                            '$weekTotal sessions logged in the last 7 days',
                            style: const TextStyle(
                                fontSize: 12, color: RzColors.textPrimary)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                          quiet
                              ? Icons.nights_stay_rounded
                              : Icons.nights_stay_outlined,
                          size: 17,
                          color: quiet
                              ? RzColors.success
                              : RzColors.brandAmber),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                            quiet
                                ? 'Quiet mode is on — sleep hours are protected'
                                : 'Quiet mode is off — sleep hours are not protected',
                            style: const TextStyle(
                                fontSize: 12, color: RzColors.textPrimary)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(Icons.timer_outlined,
                          size: 17, color: RzColors.success),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                            'Daily limit set to $limit minutes',
                            style: const TextStyle(
                                fontSize: 12, color: RzColors.textPrimary)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// REAL breathing exercise — animated 4-4-4 loop (inhale 4s, hold 4s,
/// exhale 4s) with an elapsed timer and a close button.
class _BreathingSheet extends StatefulWidget {
  const _BreathingSheet();

  @override
  State<_BreathingSheet> createState() => _BreathingSheetState();
}

class _BreathingSheetState extends State<_BreathingSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
      vsync: this, duration: const Duration(seconds: 12))..repeat();

  /// 0.0 → 0.25 inhale · 0.25 → 0.5 hold · 0.5 → 1.0 exhale + gap
  static final Animatable<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
        tween: Tween(begin: 0.55, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 33.3),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 33.3),
    TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.55)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 33.4),
  ]);

  int _elapsed = 0;
  late final ticker = Stream<int>.periodic(
      const Duration(seconds: 1), (i) => i + 1);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _phaseLabel(double t) {
    if (t < 1 / 3) return 'Breathe in…';
    if (t < 2 / 3) return 'Hold…';
    return 'Breathe out…';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: ticker,
      builder: (context, snap) {
        _elapsed = snap.data ?? 0;
        return Dialog(
          backgroundColor: RzColors.backgroundElev,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RzTheme.rXl)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Breathe with FLAREX KING',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 4),
                const Text('4 seconds in · 4 hold · 4 out',
                    style: TextStyle(
                        fontSize: 11.5, color: RzColors.textTertiary)),
                const SizedBox(height: 26),
                AnimatedBuilder(
                  animation: _ctrl,
                  builder: (context, _) {
                    final t = _ctrl.value;
                    final scale = _scale.evaluate(_ctrl);
                    return Column(
                      children: [
                        Transform.scale(
                          scale: scale,
                          child: Container(
                            width: 150,
                            height: 150,
                            decoration: BoxDecoration(
                              gradient: RzColors.brandGradient,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: RzColors.brandViolet
                                      .withValues(alpha: 0.4),
                                  blurRadius: 40 * scale,
                                  spreadRadius: 6 * scale,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.spa_rounded,
                                color: Colors.white, size: 42),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(_phaseLabel(t),
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: RzColors.textPrimary)),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Text('$_elapsed s',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: RzColors.textSecondary)),
                const SizedBox(height: 20),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close',
                      style: TextStyle(
                          color: RzColors.accent,
                          fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _WellSwitch extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _WellSwitch({
    required this.icon,
    required this.label,
    required this.sub,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, size: 22, color: RzColors.textPrimary),
      title: Text(label),
      subtitle: Text(sub),
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}

class _Group extends StatelessWidget {
  final String label;
  const _Group(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
      child: Text(label.toUpperCase(),
          style: const TextStyle(
              fontFamily: ReelzoTheme.fontFamily,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: RzColors.textTertiary)),
    );
  }
}

class _BreathCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sub;
  final VoidCallback onTap;

  const _BreathCard({
    required this.icon,
    required this.label,
    required this.sub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: RzColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: RzColors.stroke),
          ),
          child: Row(
            children: [
              Icon(icon, size: 22, color: RzColors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: RzColors.textPrimary)),
                    Text(sub,
                        style: const TextStyle(
                            fontSize: 10, color: RzColors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
