import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo/demo_sports.dart';
import '../models/sports_model.dart';
import 'subscription_providers.dart';

/// Sports hub state — the full schedule with a live ticker that moves
/// scores, minutes and viewers so matches feel like a real broadcast.
final sportsProvider =
    NotifierProvider<SportsNotifier, List<SportsMatch>>(SportsNotifier.new);

class SportsNotifier extends Notifier<List<SportsMatch>> {
  Timer? _ticker;
  final _rng = Random();
  int _ticks = 0;

  @override
  List<SportsMatch> build() {
    ref.onDispose(() => _ticker?.cancel());
    _startTicker();
    return _seed();
  }

  List<SportsMatch> _seed() => [
        for (final m in demoMatches)
          m.copyWith(
            viewers: m.status == MatchStatus.live
                ? m.viewers + _rng.nextInt(900)
                : m.viewers,
          ),
      ];

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
  }

  void _tick() {
    _ticks++;
    final next = <SportsMatch>[];
    for (final m in state) {
      if (m.status == MatchStatus.live) {
        next.add(_evolveLive(m));
      } else if (m.status == MatchStatus.upcoming && m.startsInMins > 0) {
        // Countdown to toss/kick-off; kick off live at 0.
        final mins = m.startsInMins - 1;
        next.add(mins <= 0
            ? m.copyWith(status: MatchStatus.live, note: 'KICK OFF!')
            : m.copyWith(startsInMins: mins));
      } else {
        next.add(m);
      }
    }
    state = next;
  }

  SportsMatch _evolveLive(SportsMatch m) {
    var scoreA = m.scoreA;
    var scoreB = m.scoreB;
    var note = m.note;

    if (m.sport == 'Cricket') {
      // Ball-by-ball: runs/wicket updates on the batting side (team A),
      // every ~2nd tick.
      if (_ticks % 2 == 0) {
        final parts = m.scoreA.split('/');
        if (parts.length == 2) {
          final runs = int.tryParse(parts[0]) ?? 0;
          final wkts = int.tryParse(parts[1].split(' ').first) ?? 0;
          final roll = _rng.nextInt(10);
          if (roll < 6) {
            final add = [0, 1, 1, 2, 4, 6][_rng.nextInt(6)];
            final balls = _ballsFromOvers(parts[1].split(' ').last) + 1;
            scoreA =
                '${runs + add}/${wkts} (${_oversFromBalls(balls)} ov)';
          } else if (roll == 6 && wkts < 10) {
            final balls = _ballsFromOvers(parts[1].split(' ').last) + 1;
            scoreA = '${runs}/${wkts + 1} (${_oversFromBalls(balls)} ov)';
            note = 'WICKET! 🔥';
          }
        }
      }
    } else if (m.sport == 'Football') {
      // Rare goals + minute progression.
      final minute = int.tryParse(m.note.replaceAll(RegExp(r'[^0-9]'), '')) ?? 60;
      if (_ticks % 4 == 0 && minute < 90) {
        note = "${minute + 1}'";
      }
      if (_rng.nextInt(100) < 2) {
        final a = int.tryParse(m.scoreA) ?? 0;
        final b = int.tryParse(m.scoreB) ?? 0;
        if (_rng.nextBool()) {
          scoreA = '${a + 1}';
          note = "GOAL! ${m.teamA.short} ⚽ ${minute + 1}'";
        } else {
          scoreB = '${b + 1}';
          note = "GOAL! ${m.teamB.short} ⚽ ${minute + 1}'";
        }
      }
    } else {
      note = m.note;
    }

    return m.copyWith(
      scoreA: scoreA,
      scoreB: scoreB,
      note: note,
      viewers: max(1000, m.viewers + _rng.nextInt(1600) - 700),
    );
  }

  int _ballsFromOvers(String s) {
    final p = s.split('.');
    if (p.length != 2) return 0;
    return (int.tryParse(p[0]) ?? 0) * 6 + (int.tryParse(p[1]) ?? 0);
  }

  String _oversFromBalls(int balls) =>
      '${balls ~/ 6}.${balls % 6}';

  /// Live matches for the home score-strip.
  List<SportsMatch> get liveNow =>
      state.where((m) => m.status == MatchStatus.live).toList();
}

/// Watch access — premium matches need an active Pro/Season plan.
bool canWatchMatch(SportsMatch match, bool isPremium) =>
    !match.premium || isPremium;
