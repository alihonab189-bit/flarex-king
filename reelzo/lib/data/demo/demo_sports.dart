import '../../models/sports_model.dart';

/// FLAREX LEAGUE — the OFFICIAL in-app simulation league (cricket,
/// football, kabaddi, hockey) that ships inside the app, so the sports
/// hub is alive the moment you install — no internet, no seed users.
///
/// v4.4.0 LEGALITY + HONESTY REWRITE: this board used to masquerade as
/// real-world competitions (IPL/EPL/La Liga club names with invented
/// scores and fake viewer counts) — fabricated content and unlicensed
/// branding, both banned. Every team is now an ORIGINAL FLAREX LEAGUE
/// franchise, the feed is clearly labelled as a simulation broadcast,
/// and the fake viewer counts are gone (the chat room is the real
/// social layer). Broadcast clips are bundled FLAREX productions;
/// EVERY match is FREE and ad-supported (ads-only monetization — no
/// premium paywall anywhere in sports).
const _vid1 = 'assets/demo/sports/flarex_fsl_kng_hwk.mp4';
const _vid2 = 'assets/demo/sports/flarex_fsl_tig_ryl.mp4';

final demoMatches = <SportsMatch>[
  // ── Cricket · FLAREX Premier League ─────────────────────────────────
  SportsMatch(
    id: 'm_flx_kng_hwk',
    sport: 'Cricket',
    league: 'FLAREX Premier League',
    teamA: SportsTeam(
        short: 'KNG',
        name: 'Kolkata Kings',
        flag: '👑',
        color: 0xFF7B2FF7),
    teamB: SportsTeam(
        short: 'HWK',
        name: 'Haryana Hawks',
        flag: '🦅',
        color: 0xFFF9A825),
    venue: 'FLAREX Arena, Kolkata',
    status: MatchStatus.live,
    scoreA: '148/3',
    scoreB: '—',
    note: '16.2 ov · RRR 9.40',
    viewers: 0,
    premium: false, // ads-only — every match free
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_01.png',
  ),
  SportsMatch(
    id: 'm_flx_tig_ryl',
    sport: 'Cricket',
    league: 'FLAREX Premier League',
    teamA: SportsTeam(
        short: 'TIG', name: 'Telangana Tigers', flag: '🐯', color: 0xFFD5152D),
    teamB: SportsTeam(
        short: 'RYL', name: 'Rajkot Royals', flag: '🛡️', color: 0xFF1C2C5B),
    venue: 'FLAREX Dome, Hyderabad',
    status: MatchStatus.live,
    scoreA: '96/4',
    scoreB: '183/6',
    note: 'Chase on! Need 88 off 42',
    viewers: 0,
    premium: false, // FREE — ad-supported
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_02.png',
  ),
  SportsMatch(
    id: 'm_flx_gjt_dcd',
    sport: 'Cricket',
    league: 'FLAREX Premier League',
    teamA: SportsTeam(
        short: 'GJT', name: 'Gujarat Jaguars', flag: '⚡', color: 0xFF00897B),
    teamB: SportsTeam(
        short: 'DCD', name: 'Delhi Dynamos', flag: '🐅', color: 0xFF17449B),
    venue: 'FLAREX Ring, Ahmedabad',
    status: MatchStatus.upcoming,
    startsInMins: 40,
    note: 'Toss at 7:00 PM',
    viewers: 0,
    premium: false,
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_03.png',
  ),
  SportsMatch(
    id: 'm_flx_srh_pbt',
    sport: 'Cricket',
    league: 'FLAREX Premier League',
    teamA: SportsTeam(
        short: 'SPR', name: 'Surat Spartans', flag: '🌶️', color: 0xFFF26522),
    teamB: SportsTeam(
        short: 'PBT', name: 'Punjab Thunders', flag: '🦁', color: 0xFFD71920),
    venue: 'FLAREX Oval, Multan',
    status: MatchStatus.upcoming,
    startsInMins: 150,
    viewers: 0,
    premium: false, // ads-only — every match free
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_04.png',
  ),
  SportsMatch(
    id: 'm_flx_lsg_rrx',
    sport: 'Cricket',
    league: 'FLAREX Premier League',
    teamA: SportsTeam(
        short: 'LSG', name: 'Lucknow Lions', flag: '🛡️', color: 0xFF0057A6),
    teamB: SportsTeam(
        short: 'RRX', name: 'Ranchi Riders', flag: '🏇', color: 0xFFC2185B),
    venue: 'FLAREX Bowl, Lucknow',
    status: MatchStatus.upcoming,
    startsInMins: 1440,
    viewers: 0,
    premium: false,
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_05.png',
  ),
  // ── Football · FLAREX Super League ──────────────────────────────────
  SportsMatch(
    id: 'm_flx_mrn_lko',
    sport: 'Football',
    league: 'FLAREX Super League',
    teamA: SportsTeam(
        short: 'MRN', name: 'Mysore Mariners', flag: '⚓', color: 0xFF00A6E2),
    teamB: SportsTeam(
        short: 'LKO', name: 'Lucknow Legends', flag: '🔥', color: 0xFFC8102E),
    venue: 'FLAREX Ground, Mysore',
    status: MatchStatus.live,
    scoreA: '2',
    scoreB: '1',
    note: "62' Second half",
    viewers: 0,
    premium: false,
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_06.png',
  ),
  SportsMatch(
    id: 'm_flx_mad_brc',
    sport: 'Football',
    league: 'FLAREX Super League',
    teamA: SportsTeam(
        short: 'MAD', name: 'Midnapore Maroons', flag: '⚽', color: 0xFFEE8707),
    teamB: SportsTeam(
        short: 'BRC', name: 'Baroda Blues', flag: '🔵', color: 0xFF004D98),
    venue: 'FLAREX Stadium, Midnapore',
    status: MatchStatus.upcoming,
    startsInMins: 300,
    note: 'Local derby — full house expected',
    viewers: 0,
    premium: false,
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_07.png',
  ),
  // ── Kabaddi · FLAREX Kabaddi League ─────────────────────────────────
  SportsMatch(
    id: 'm_flx_pkl_pat',
    sport: 'Kabaddi',
    league: 'FLAREX Kabaddi League',
    teamA: SportsTeam(
        short: 'PAT', name: 'Patna Panthers', flag: '🐆', color: 0xFF1565C0),
    teamB: SportsTeam(
        short: 'JAI', name: 'Jaipur Jaguars', flag: '🐆', color: 0xFFE64A19),
    venue: 'FLAREX Mat, Patna',
    status: MatchStatus.live,
    scoreA: '24',
    scoreB: '21',
    note: 'Super Tackle!',
    viewers: 0,
    premium: false,
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_08.png',
  ),
  // ── Hockey · FLAREX Hockey League ───────────────────────────────────
  SportsMatch(
    id: 'm_flx_hil_del',
    sport: 'Hockey',
    league: 'FLAREX Hockey League',
    teamA: SportsTeam(
        short: 'DEL', name: 'Delhi Dribblers', flag: '🏑', color: 0xFF2E7D32),
    teamB: SportsTeam(
        short: 'JLS', name: 'Jalgaon Jets', flag: '✈️', color: 0xFF6A1B9A),
    venue: 'FLAREX Turf, Delhi',
    status: MatchStatus.finished,
    scoreA: '4',
    scoreB: '2',
    note: 'Full time',
    viewers: 0,
    premium: false,
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_09.png',
  ),
  SportsMatch(
    id: 'm_flx_fsl_chn',
    sport: 'Football',
    league: 'FLAREX Super League',
    teamA: SportsTeam(
        short: 'CHN', name: 'Chilika Chargers', flag: '⚡', color: 0xFF03A9F4),
    teamB: SportsTeam(
        short: 'ARS', name: 'Aurangabad Arrows', flag: '🎯', color: 0xFFEF3C3C),
    venue: 'FLAREX Park, Chilika',
    status: MatchStatus.finished,
    scoreA: '1',
    scoreB: '1',
    note: 'Full time',
    viewers: 0,
    premium: false,
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_10.png',
  ),
];
