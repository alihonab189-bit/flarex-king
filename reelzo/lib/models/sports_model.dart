/// Sports live model — matches, teams, scores, access tier.
enum MatchStatus { live, upcoming, finished }

class SportsTeam {
  final String short; // e.g. CSK
  final String name; // e.g. Chennai Super Kings
  final String flag; // emoji crest
  final int color; // primary jersey color

  const SportsTeam({
    required this.short,
    required this.name,
    required this.flag,
    required this.color,
  });
}

class SportsMatch {
  final String id;
  final String sport; // Cricket · Football · Kabaddi · Hockey
  final String league; // FLAREX Premier League · Super League · Kabaddi · Hockey
  final SportsTeam teamA;
  final SportsTeam teamB;
  final String venue;
  final MatchStatus status;
  final String scoreA; // "148/3 (16.2)" or "2"
  final String scoreB;
  final String note; // "RRR 9.40" / "62'" / "Super Over!"
  final int viewers;
  final bool premium; // premium = Pro/Season subscribers; free = ads
  final int startsInMins; // upcoming countdown
  final String videoUrl; // demo broadcast feed
  final String thumb; // cover art asset

  const SportsMatch({
    required this.id,
    required this.sport,
    required this.league,
    required this.teamA,
    required this.teamB,
    required this.venue,
    required this.status,
    this.scoreA = '0',
    this.scoreB = '0',
    this.note = '',
    this.viewers = 0,
    this.premium = false,
    this.startsInMins = 0,
    required this.videoUrl,
    required this.thumb,
  });

  SportsMatch copyWith({
    MatchStatus? status,
    String? scoreA,
    String? scoreB,
    String? note,
    int? viewers,
    int? startsInMins,
  }) {
    return SportsMatch(
      id: id,
      sport: sport,
      league: league,
      teamA: teamA,
      teamB: teamB,
      venue: venue,
      status: status ?? this.status,
      scoreA: scoreA ?? this.scoreA,
      scoreB: scoreB ?? this.scoreB,
      note: note ?? this.note,
      viewers: viewers ?? this.viewers,
      premium: premium,
      startsInMins: startsInMins ?? this.startsInMins,
      videoUrl: videoUrl,
      thumb: thumb,
    );
  }
}
