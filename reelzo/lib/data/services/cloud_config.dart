/// FLAREX KING — REAL Firebase backend configuration.
///
/// Project: flarex-be4af (REAL Google Firebase project).
/// Auth (Email/Password) is LIVE. RTDB + Storage activate the moment the
/// owner pastes the rules (see /docs/rules_rtdb.json + rules_storage.txt).
///
/// Everything talks to Google's production endpoints over HTTPS:
///  • Identity Toolkit  — accounts:signUp / signInWithPassword / update …
///  • Secure Token API  — refresh-token rotation (1 h access tokens)
///  • Realtime Database — REST reads/writes + SSE realtime streams
///  • Firebase Storage  — resumable-style media uploads (public read URLs)
class CloudConfig {
  CloudConfig._();

  // ── Project identity (flarex-be4af) ────────────────────────────────────
  static const apiKey = 'AIzaSyApMwubFQfThN1lhaH6VChIebmCA2twFW8';
  static const projectId = 'flarex-be4af';
  static const dbUrl = 'https://flarex-be4af-default-rtdb.firebaseio.com';
  static const storageBucket = 'flarex-be4af.firebasestorage.app';
  static const messagingSenderId = '159516023787';

  // ── Google endpoints ───────────────────────────────────────────────────
  static const idpBase = 'https://identitytoolkit.googleapis.com/v1';
  static const tokenBase = 'https://securetoken.googleapis.com/v1';
  static String get dbBase => '$dbUrl';
  static String get storageBase =>
      'https://firebasestorage.googleapis.com/v0/b/$storageBucket/o';

  // ── RTDB node map (the REAL data model) ────────────────────────────────
  // users/{uid}             → profile: username,name,bio,photo,counts,flags
  // usernames/{lowercase}   → uid          (uniqueness lock)
  // posts/{postId}          → posts AND reels (type: 'post' | 'reel')
  // postLikes/{postId}/{uid}= true
  // comments/{postId}/{cid} → {uid,text,image,ts,likes}
  // stories/{uid}/{sid}     → {media,thumb,text,ts,views,seenBy{}}
  // follows/{uid}/following/{target} = true      (who uid follows)
  // follows/{uid}/followers/{target} = true      (who follows uid)
  // followRequests/{to}/{from} = {from,ts}
  // chats/{chatId}/msgs/{mid} → {from,text?,media?,reelId?,ts}
  // chats/{chatId}/meta     → {type,members{},admins{},name,photo,lastMsg,lastTs}
  // userChats/{uid}/{chatId}→ {lastTs,unread,peer}
  // notifications/{uid}/{n} → {type,from,text,ts,read,targetId,preview}
  // lives/{uid}             → {id,title,category,startedAt,viewers}
  // liveComments/{liveId}/{mid} → {uid,text,ts}
  // presence/{uid}          → {ts}  heartbeat (online = ts < 120 s)
  // mediaCache/{hash}       → {b64,mime,ts}  (small-image fallback channel)
  // reports/{id}            → {by,target,reason,detail,ts}
  // saves/{uid}/{postId}    → collection name (cloud-synced saved posts)
  static const nUsers = 'users';
  static const nUsernames = 'usernames';
  static const nPosts = 'posts';
  static const nPostLikes = 'postLikes';
  static const nComments = 'comments';
  static const nStories = 'stories';
  static const nFollows = 'follows';
  static const nFollowRequests = 'followRequests';
  static const nChats = 'chats';
  static const nUserChats = 'userChats';
  static const nNotifications = 'notifications';
  static const nLives = 'lives';
  static const nLiveComments = 'liveComments';
  static const nPresence = 'presence';
  static const nMediaCache = 'mediaCache';
  static const nReports = 'reports';
  static const nSaves = 'saves';
  // ── Social ecosystem (real network surfaces) ──
  static const nMarket = 'market';           // marketplace listings
  static const nEvents = 'events';           // events & fundraisers
  static const nRooms = 'audioRooms';        // audio room sessions
  static const nRoomThreads = 'roomThreads'; // in-room chat
  static const nRoomAudio = 'roomAudio';     // walkie-talkie segments
  static const nLiveFrames = 'liveFrames';   // live video frames
  static const nCalls = 'calls';             // call signaling

  // ── Timing (every network op is time-boxed — the app NEVER hangs) ──────
  static const opTimeout = Duration(seconds: 10);
  static const bootTimeout = Duration(seconds: 12);
  static const splashCeiling = Duration(seconds: 6);
  static const presenceEvery = Duration(seconds: 45);
  static const onlineWindowMs = 120000; // 2 min
}
