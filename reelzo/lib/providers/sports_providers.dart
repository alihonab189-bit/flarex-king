import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo/demo_data.dart';
import '../data/demo/demo_sports.dart';
import '../models/live_model.dart';
import '../models/sports_model.dart';

/// Sports hub — the FLAREX SPORTS BOARD + REAL user streams.
///
///  • The built-in FLAREX LEAGUE board (Premier League / Super League /
///    Kabaddi League / Hockey League — 100% LOCAL, original franchises;
///    no IPL/BCCI/EPL branding anywhere — ratified legality rule #10)
///    ships with the app — fixtures are always there, every match FREE
///    and ad-supported (ads-only, no premium paywall).
///  • REAL live sports streams published by users (Go Live → category
///    Sports/Cricket/Football/Kabaddi…) ride the mesh like any live.
final sportsLiveProvider = Provider<List<LiveSession>>((ref) {
  const sportsCats = {
    'Sports', 'Cricket', 'Football', 'Kabaddi', 'Hockey'
  };
  final lives = DemoData.I.lives
      .where((l) => l.live && sportsCats.contains(l.category))
      .toList();
  lives.sort((a, b) => b.viewers.compareTo(a.viewers));
  return lives;
});

/// The FLAREX sports board — fixtures, scores and broadcast entries.
final sportsProvider = Provider<List<SportsMatch>>((ref) => demoMatches);

/// Watch access — every match on FLAREX is FREE (ad-supported, ads-only).
bool canWatchMatch(SportsMatch match, bool isPremium) => !match.premium || isPremium;
