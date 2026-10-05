# Reelzo 🎬

**Reel. Share. Go Viral.** — Ultra-fast, beautiful social video & photo sharing app built with **Flutter + Dart**.

![Platform](https://img.shields.io/badge/platform-Android%20%7C%20iOS%20%7C%20Web-8B5CF6) ![Flutter](https://img.shields.io/badge/Flutter-3.47+-EC4899) ![Architecture](https://img.shields.io/badge/state-Riverpod-F59E0B)

## ✨ What's inside

Reelzo ships a production-grade social experience across 20+ modules:

| Module | Highlights |
|---|---|
| 🔐 **Auth & Profile** | Email/Password · Phone/OTP · Google & Apple OAuth · profile editing (photo, bio, pronouns, links) · verified badges · Creator/Business/Personal account types · multi-account switching · private accounts · block/restrict/mute/report · deactivate/delete |
| 🏠 **Home & Feed** | Following + For You feeds · posts & carousels · double-tap like with heart burst · comments with replies & reactions · repost · save · captions with #hashtags & @mentions · location & music chips · alt text · post editing · pin · hide like count · disable comments · archive/delete |
| 🎬 **Reels** | Full-screen vertical snap feed · gesture likes · spinning audio disc · follow inline · collab & remix badges · camera capture UI (speed, effects, timer, align, flip) · reel editor (trim, 7 filters, voiceover, music, text, stickers, cover picker) · save/share/comment/like |
| 📸 **Stories** | Photo + text stories · 6 gradient themes · progress segments · interactive stickers: **polls, quizzes, emoji sliders, countdowns, links, location, mentions, question box, Add Yours, GIFs** · reactions & replies · Close Friends privacy · auto-archive · highlights |
| 💬 **Messaging** | 1:1 & group chats · voice notes with waveform · photos/GIFs/stickers · emoji reactions · message replies · edit/unsend/pin · disappearing messages (24h/7d/90d) · read receipts · typing indicators · online status · message requests · chat themes · voice & video call screens · shared media |
| 🔴 **Live** | Live discovery grid · immersive viewer with floating hearts particle field · ambient live comments · gifts (6 tiers) · viewer count drift · guest/co-host UI · host moderation controls · replays · go-live setup with categories & covers |
| 💰 **Creator Suite** | Professional dashboard (reach, impressions, followers, engagement) · animated area charts · follower growth (30d) · audience breakdown (age, gender, top cities, active hours) · content performance · monetization wallet (₹) with payouts & 6 income streams · subscriptions · promotions wizard (budget/duration/goal/audience) |
| 🔎 **Discovery** | Explore masonry grid · trending tags & audio · search across users/posts/reels/tags/audio/places with 6 result tabs · suggested accounts |
| 🔔 **Notifications** | Grouped (today/this week) · 13 notification types · inline follow-request actions · security & login alerts · mark all read |
| 🛡️ **Privacy & Security** | Private account toggle · 2FA · login alerts · active sessions management · comment/mention/tag controls · hidden words filter · sensitive content gate · blocked/restricted/muted lists |
| ⚙️ **Settings** | Account center · dark/light theme · language picker · data saver · accessibility (reduce motion, bold text, screen-reader labels) · download your information · supervision/parental controls · activity history |
| 🤖 **AI** | Per-device smart AI agent (RzAgent: heal/deliver/prefetch) · smart AI routing for every call & message · on-device support assistant |

## 🚀 Quick start

### Run the APK
The release APK is pre-built and signed — install on any Android 7.0+ device:
```
Reelzo-v1.0.0-release.apk
```

### Build from source
```bash
git clone <this repo> && cd reelzo
flutter pub get
flutter run                 # demo mode, no keys needed
flutter build apk --release # or build your own
```

### Demo Mode (zero config)
The app boots into **Demo Mode** with a full in-memory social graph:
12 users, 20 posts, 10 reels, 7 story groups with interactive stickers,
7 conversations with simulated replies, 8 live rooms with ambient chat,
and 15 notifications. No cloud keys or internet required — all media
is bundled gradient art.

## FLAREX NET — the network engine (v4.4)

FLAREX KING runs on **FLAREX DIRECT**, an independent device-to-device mesh —
there is NO Firebase, NO cloud database, NO internet dependency anywhere:

- **RzNodeDB** (`lib/data/services/rz_node_db.dart`) — the embedded database
  engine: path-addressed document tree, write-ahead journal, snapshot
  compaction, live subscriptions, atomic increments.
- **RzChunkVault** — the opaque 3GB per-device vault: content-hash chunking,
  dedupe, LRU eviction. Contents are never inspectable — even by the owner.
- **RzMesh** — the FLAREX DIRECT transport: NSD discovery, direct TCP links,
  chain topology at login, store-and-forward outbox, TTL relay, chunk sync,
  gossip manifests (posts/users/stories/market/events/rooms/follows/lives).
- **RzSync** — the sync brain: dataset merges, receipts, notifications,
  call signalling, live/room control planes.
- **RzAgent** — the per-device SMART AI AGENT: heal, deliver, prefetch,
  guard. Runs autonomously on every device.
- **FLAREX STORAGE GRID** — every device contributes 3GB to a collective
  pool (3B users = 9B GB).

## Build

```
flutter build apk --release --target-platform android-arm64
```

## 🏗 Architecture

```
lib/
├── main.dart                 # bootstrap + FLAREX NET init
├── app.dart                  # MaterialApp.router + theme controller
├── core/
│   ├── constants/            # app-wide constants
│   ├── theme/                # Dark Premium design system (RzColors, ReelzoTheme)
│   ├── router/               # go_router — 25+ routes, shell + full-screen
│   └── utils/                # formatters
├── models/                   # 8 pure-Dart models (user, post, reel, story, …)
├── data/
│   ├── services/             # FLAREX NET engine (mesh/DB/vault/agent)
│   ├── demo/                 # DemoData — loads bundled dataset
│   └── repositories/         # Auth/Content/Chat/Live/Notification repos
│                             #   (abstract contracts + FLAREX NET impls)
├── providers/                # Riverpod Notifiers per feature
├── widgets/                  # design-system components (glass, avatar, charts…)
└── features/                 # 12 feature folders, 30+ screens
```

**Layering**: `UI (features)` → `State (providers)` → `Repositories` → `FLAREX NET (RzSync | RzMesh | RzNodeDB | RzChunkVault | RzAgent)`.
Repositories are swappable at runtime via `FirebaseService.demoMode`.

## 🧰 Tech stack
- **Flutter 3.47 / Dart 3** — null-safe, M3
- **flutter_riverpod** — Notifier/AsyncNotifier state
- **go_router** — declarative navigation + StatefulShellRoute
- **Firebase** — core, auth, firestore, storage, messaging (auto-activating)
- **share_plus, image_picker, video_player, cached_network_image** — platform features
- **Inter variable font** bundled for offline-perfect typography
- **CustomPainter** — area charts, hearts particle field, align grids

## 📦 Build artifacts
- `Reelzo-v1.0.0-release.apk` — signed release build (arm64-v8a, 18 MB)
- `reelzo_demo_dataset.json` — the seeded demo dataset
- Architecture diagram: `Reelzo_Architecture.png`

## 🗺 Roadmap hooks (production wiring)
- Real video encoding: wire `camera` + `video_editor` into the reel editor screen
- WebRTC live guests: replace the mock guest flow in `live_repository.dart`
- Push notifications: `firebase_messaging` is already a dependency — register tokens in `notification_repository.dart`
- Recommendations: swap `recommendedFeed()` in `content_repository.dart` for a Cloud Function call
