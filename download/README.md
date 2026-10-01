# FLAREX — v2.5.0

FLAREX (package `com.reelzo.reelzo`) is a full-feature social & short-video app built with Flutter.
This APK installs **in-place over any previous FLAREX build** (same signing certificate, SHA-256 `95413b3e…`).

## What's new in v2.5.0

### Story viewer fixed — the screen now REALLY opens
- Root cause of “story screen doesn't come, only the song plays”: the viewer loaded the story in a
  post-frame callback **without calling setState** — the first frame (a black loading scaffold) never
  rebuilt while the progress timer + music already ran. Now the screen renders instantly.
- Video stories with an attached track: if that track fails, the clip **un-mutes its own sound**
  (no more black screen + music only, no more silent stories).
- Attached tracks fail fast (missing files are detected before the player's slow timeout) and
  playback is verified after start.

### Story photos/videos can finally be made small & big
- New **Instagram-style framing** in the story composer: **pinch to zoom, drag to move,
  double-tap to reset** — for photo AND video stories.
- The framing is saved with the story, so viewers see the exact same crop/position the author set.
- On-screen hint chip: “Pinch to resize · Drag to move · Double-tap reset”.

### Reels + post audio hardened (reel✅ + audio❌ gone for good)
- Attached music on a reel now: checks the file exists first (instant fallback instead of
  seconds of silence), verifies playback actually started, and un-mutes the clip on any failure.
- One play attempt per activation — no more hot retry loops on broken tracks; a fresh attempt
  happens when you swipe back to the reel.
- Post music chips got the same fail-fast + verify + clip-unmute treatment.

### Reels ads & sponsored (kept from v2.4.0)
- Ads between organic reels (first after 3, then every ~4), rendered exactly like normal reels
  with a Sponsored chip, real CTA links, like/share working, honest comments-off.

### Refer & Earn (kept from v2.4.0)
- “Refer friends on WhatsApp” button on the profile screen with a pre-filled invite + personal
  refer code.

### Misc
- Version 2.5.0 (16), **dual-ABI native libs (arm64-v8a + armeabi-v7a)**, stripped, zipaligned,
  signed (v1+v2+v3+v4) — installs on 32-bit and 64-bit devices again.

## Install
1. Download `Flarex-v2.5.0-release.apk` to an Android 7.0+ phone (32/64-bit).
2. Allow “install from this source” when prompted.
3. Installing over an older FLAREX keeps all local data (posts, reels, chats).

## Contents
| File | Purpose |
|------|---------|
| `Flarex-v2.5.0-release.apk` | Signed release build (install this) |
| `Flarex-v2.5.0-release.apk.idsig` | v4 signature file for incremental installs |
| `flarex_source_code.zip` | Full Flutter source (322 files, incl. `reelzo/android/reelzo-release.keystore`) |

## Build recipe (from source)
```
flutter pub get
flutter build apk --release --target-platform android-arm,android-arm64
bash scripts/strip_sign_v250.sh   # strip .so → zipalign → apksigner (keystore inside source zip)
```
