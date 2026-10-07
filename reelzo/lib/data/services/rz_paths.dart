/// FLAREX KING v4.0.0 — FLAREX NET database layout.
///
/// The app has NO Firebase. Every byte lives inside [RzNodeDB], the app's
/// own embedded database engine, using the path map below. Mesh peers gossip
/// these same paths between devices, so a path is both a local address and
/// the wire format for the network.
class RzDbPaths {
  RzDbPaths._();

  // ── Identity ───────────────────────────────────────────────────────────
  static const nUsers = 'users'; // users/{nodeId} → profile
  static const nUsernames = 'usernames'; // usernames/{lowercase} → nodeId
  static const nPresence = 'presence'; // presence/{nodeId} → {ts}

  // ── Content ────────────────────────────────────────────────────────────
  static const nPosts = 'posts'; // posts/{id} → posts AND reels
  static const nPostLikes = 'postLikes'; // postLikes/{postId}/{nodeId} = true
  static const nComments = 'comments'; // comments/{postId}/{cid}
  static const nStories = 'stories'; // stories/{nodeId}/{sid}
  static const nFollows = 'follows'; // follows/{nodeId}/following|followers
  static const nFollowRequests = 'followRequests';

  // ── Chats ──────────────────────────────────────────────────────────────
  static const nChats = 'chats'; // chats/{chatId}/meta + /msgs/{mid}
  static const nUserChats = 'userChats'; // userChats/{nodeId}/{chatId}

  // ── Notifications / lives / saves / reports ───────────────────────────
  static const nNotifications = 'notifications';
  static const nLives = 'lives';
  static const nLiveComments = 'liveComments';
  static const nLiveFrames = 'liveFrames';
  static const nSaves = 'saves';
  static const nReports = 'reports';

  // ── Social ecosystem ───────────────────────────────────────────────────
  static const nMarket = 'market';
  static const nEvents = 'events';
  static const nRooms = 'rooms';
  static const nRoomThreads = 'roomThreads';
  static const nRoomAudio = 'roomAudio';
  static const nLiveAudio = 'liveAudio'; // v4.4.0 — live voice track

  // ── FLAREX NET internals (not user content) ────────────────────────────
  static const nVaultAccounts = 'vault/accounts'; // salted credential records
  static const nVaultManifests = 'vault/manifests'; // chunked media manifests
  static const nLedger = 'vault/ledger'; // v4.6.3 — storage top-up receipts
  // v4.7.1 — per-account storage plan (userQuota/{uid} → bytes). Every user
  // on the device carries their OWN quota: minimum 3GB, maximum 5TB.
  static const nUserQuota = 'vault/userQuota';
  static const nMeshPeers = 'mesh/peers'; // last-known peers (persisted)
  static const nMeshOutbox = 'mesh/outbox'; // store-and-forward queue
  // v4.4.0 GUARD — Smart AI Firewall + report/ban state (all persisted).
  static const nGuardBanned = 'guard/banned'; // guard/banned/{id} → {reason}
  static const nGuardReports = 'guard/reports'; // guard/reports/{id} → record
  static const nGuardQuarantine =
      'guard/quarantine'; // guard/quarantine/{node} → {until}
}
