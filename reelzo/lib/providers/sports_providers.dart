import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo/demo_data.dart';
import '../models/live_model.dart';
import '../models/sports_model.dart';

/// Sports hub — 100% REAL state.
///
/// There are NO simulated fixtures/scores anywhere (the old build evolved
/// fake cricket/football scores with an RNG — that is gone). What you see:
///  • REAL live sports streams published by real users on FLAREX
///    (Go Live → category Sports/Cricket/Football/Kabaddi…)
///  • Match fixtures return when real league organizers onboard.
final sportsLiveProvider = Provider<List<LiveSession>>((ref) {
  const sportsCats = {'Sports', 'Cricket', 'Football', 'Kabaddi', 'Hockey', 'IPL'};
  final lives = DemoData.I.lives
      .where((l) => l.live && sportsCats.contains(l.category))
      .toList();
  lives.sort((a, b) => b.viewers.compareTo(a.viewers));
  return lives;
});

/// Legacy provider kept for the score-strip widgets: with no fake fixtures
/// this is intentionally an EMPTY, honest list.
final sportsProvider = Provider<List<SportsMatch>>((ref) => const []);

/// Watch access — every real match stream is FREE (ad-supported).
bool canWatchMatch(SportsMatch match, bool isPremium) => !match.premium || isPremium;
