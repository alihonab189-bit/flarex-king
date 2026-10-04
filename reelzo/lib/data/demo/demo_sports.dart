import '../../models/sports_model.dart';

/// FLAREX SPORTS BOARD — the built-in league schedule (cricket, football,
/// kabaddi, hockey) that ships inside the app, so the sports hub is alive
/// the moment you install — no internet, no seed users. Broadcast feeds are
/// bundled FLAREX streams; EVERY match is FREE and ad-supported (ads-only
/// monetization — no premium paywall anywhere in sports).
const _vid1 = 'assets/demo/sports/ipl_csk_mi.mp4';
const _vid2 = 'assets/demo/sports/ipl_rcb_kkr.mp4';

final demoMatches = <SportsMatch>[
  // ── Cricket · IPL 2026 ──────────────────────────────────────────────
  SportsMatch(
    id: 'm_ipl_csk_mi',
    sport: 'Cricket',
    league: 'IPL 2026',
    teamA: SportsTeam(
        short: 'CSK',
        name: 'Chennai Super Kings',
        flag: '🦁',
        color: 0xFFF9CD05),
    teamB: SportsTeam(
        short: 'MI',
        name: 'Mumbai Indians',
        flag: '🗡️',
        color: 0xFF004B8D),
    venue: 'M. A. Chidambaram Stadium, Chennai',
    status: MatchStatus.live,
    scoreA: '148/3',
    scoreB: '—',
    note: '16.2 ov · RRR 9.40',
    viewers: 284000,
    premium: false, // ads-only — every match free
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_01.png',
  ),
  SportsMatch(
    id: 'm_ipl_rcb_kkr',
    sport: 'Cricket',
    league: 'IPL 2026',
    teamA: SportsTeam(
        short: 'RCB',
        name: 'Royal Challengers Bengaluru',
        flag: '🔥',
        color: 0xFFD5152D),
    teamB: SportsTeam(
        short: 'KKR',
        name: 'Kolkata Knight Riders',
        flag: '👑',
        color: 0xFF3A225D),
    venue: 'M. Chinnaswamy Stadium, Bengaluru',
    status: MatchStatus.live,
    scoreA: '96/4',
    scoreB: '183/6',
    note: 'Chase on! Need 88 off 42',
    viewers: 197000,
    premium: false, // FREE — ad-supported
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_02.png',
  ),
  SportsMatch(
    id: 'm_ipl_gt_dc',
    sport: 'Cricket',
    league: 'IPL 2026',
    teamA: SportsTeam(
        short: 'GT', name: 'Gujarat Titans', flag: '⚡', color: 0xFF1C2C5B),
    teamB: SportsTeam(
        short: 'DC', name: 'Delhi Capitals', flag: '🐅', color: 0xFF17449B),
    venue: 'Narendra Modi Stadium, Ahmedabad',
    status: MatchStatus.upcoming,
    startsInMins: 40,
    note: 'Toss at 7:00 PM',
    viewers: 12400,
    premium: false,
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_03.png',
  ),
  SportsMatch(
    id: 'm_ipl_srh_pbks',
    sport: 'Cricket',
    league: 'IPL 2026',
    teamA: SportsTeam(
        short: 'SRH', name: 'Sunrisers Hyderabad', flag: '🍊', color: 0xFFF26522),
    teamB: SportsTeam(
        short: 'PBKS', name: 'Punjab Kings', flag: '🦁', color: 0xFFD71920),
    venue: 'Rajiv Gandhi Intl. Stadium, Hyderabad',
    status: MatchStatus.upcoming,
    startsInMins: 150,
    viewers: 8100,
    premium: false, // ads-only — every match free
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_04.png',
  ),
  SportsMatch(
    id: 'm_ipl_lsg_rr',
    sport: 'Cricket',
    league: 'IPL 2026',
    teamA: SportsTeam(
        short: 'LSG', name: 'Lucknow Super Giants', flag: '🛡️', color: 0xFF0057A6),
    teamB: SportsTeam(
        short: 'RR', name: 'Rajasthan Royals', flag: '👑', color: 0xFFEA1A85),
    venue: 'Ekana Stadium, Lucknow',
    status: MatchStatus.finished,
    scoreA: '201/8',
    scoreB: '198/5',
    note: 'LSG won by 3 runs',
    viewers: 0,
    premium: false,
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_01.png',
  ),
  // ── Football ────────────────────────────────────────────────────────
  SportsMatch(
    id: 'm_epl_mci_liv',
    sport: 'Football',
    league: 'Premier League',
    teamA: SportsTeam(
        short: 'MCI', name: 'Manchester City', flag: '🩵', color: 0xFF6CABDD),
    teamB: SportsTeam(
        short: 'LIV', name: 'Liverpool FC', flag: '🔴', color: 0xFFC8102E),
    venue: 'Etihad Stadium, Manchester',
    status: MatchStatus.live,
    scoreA: '2',
    scoreB: '1',
    note: "62' · Haaland 34' 58'",
    viewers: 156000,
    premium: false, // ads-only — every match free
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_03.png',
  ),
  SportsMatch(
    id: 'm_isl_mohun_eb',
    sport: 'Football',
    league: 'Indian Super League',
    teamA: SportsTeam(
        short: 'MBSG',
        name: 'Mohun Bagan SG',
        flag: '💚',
        color: 0xFF00693E),
    teamB: SportsTeam(
        short: 'EBFC',
        name: 'East Bengal FC',
        flag: '❤️',
        color: 0xFFE03A3E),
    venue: 'Salt Lake Stadium, Kolkata',
    status: MatchStatus.live,
    scoreA: '1',
    scoreB: '1',
    note: "71' · Kolkata Derby 🔥",
    viewers: 88000,
    premium: false, // FREE
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_02.png',
  ),
  SportsMatch(
    id: 'm_ucl_rma_bar',
    sport: 'Football',
    league: 'La Liga',
    teamA: SportsTeam(
        short: 'RMA', name: 'Real Madrid', flag: '⚪', color: 0xFFEE8707),
    teamB: SportsTeam(
        short: 'BAR', name: 'FC Barcelona', flag: '🔵', color: 0xFF004D98),
    venue: 'Santiago Bernabéu, Madrid',
    status: MatchStatus.upcoming,
    startsInMins: 25,
    note: 'El Clásico 🇪🇸',
    viewers: 21400,
    premium: false, // ads-only — every match free
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_04.png',
  ),
  // ── Kabaddi & Hockey ───────────────────────────────────────────────
  SportsMatch(
    id: 'm_pkl_jai_pat',
    sport: 'Kabaddi',
    league: 'Pro Kabaddi',
    teamA: SportsTeam(
        short: 'JPP', name: 'Jaipur Pink Panthers', flag: '🐆', color: 0xFFE4007C),
    teamB: SportsTeam(
        short: 'PAT', name: 'Patna Pirates', flag: '🏴‍☠️', color: 0xFF0F9D58),
    venue: 'Gachibowli Indoor Stadium, Hyderabad',
    status: MatchStatus.upcoming,
    startsInMins: 85,
    viewers: 5300,
    premium: false,
    videoUrl: _vid1,
    thumb: 'assets/demo/live/live_01.png',
  ),
  SportsMatch(
    id: 'm_hil_pun_jsw',
    sport: 'Hockey',
    league: 'Hockey India League',
    teamA: SportsTeam(
        short: 'PUN', name: 'Punjab FC', flag: '🏑', color: 0xFFFFB300),
    teamB: SportsTeam(
        short: 'JSW', name: 'JSW Soorma', flag: '⚔️', color: 0xFF2E7DD1),
    venue: 'Major Dhyan Chand Stadium, Delhi',
    status: MatchStatus.finished,
    scoreA: '4',
    scoreB: '2',
    note: 'Punjab won by 2 goals',
    viewers: 0,
    premium: false,
    videoUrl: _vid2,
    thumb: 'assets/demo/live/live_03.png',
  ),
];
