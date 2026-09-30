# FLAREX — v2.4.0

FLAREX (package `com.reelzo.reelzo`) is a full-feature social & short-video app built with Flutter.
This APK installs **in-place over any previous FLAREX build** (same signing certificate, SHA-256 `95413b3e…`).

## What's new in v2.4.0

### Sponsored placements in Reels (ads)
- Ads now appear **between organic reels** (first after 3 reels, then roughly every 4) and render exactly like a normal reel — full-screen creative, engagement rail, caption block, spinning-disc area — with a clear **Sponsored** chip.
- 6 rotating promotional campaigns (Fantasy11, ShopKart, Zesty Eats, CryptoX, FlyGo, GLOW Beauty) with animated brand creatives, headline, sub-line and a real CTA button that opens the advertiser link in the browser.
- Like / share work for real; comments are off for ads; save is honestly declined; an "Why am I seeing this ad?" sheet explains the placement.

### Reels playback overhaul — reel + audio always together
- Root cause of “reel plays but no audio” / “audio plays but no reel” was an **Android audio-focus war**: the attached-track player and the clip's ExoPlayer both grabbed focus on the same page and randomly muted each other.
- All attached-track players now run **focus-free (`AudioContextConfigFocus.mixWithOthers`)** — they coexist with the video engine instead of fighting it.
- If an attached music file is missing or broken, the reel **automatically un-mutes its own clip** — a reel is never silent by accident.
- Volume toggles apply immediately even while a clip is still initializing (previously a fast unmute was lost and the reel stayed silent forever).
- Photo reels get a slow Ken Burns zoom so they feel alive instead of a frozen poster.

### Post + Story audio fixed the same way
- A post with video **and** attached music now really plays that music (the clip renders muted); if the track fails, the clip un-mutes — the post is never silent.
- Video stories with an attached track now mute the clip and play the track focus-free; video stories without a track keep their own recorded sound.

### Refer & Earn (WhatsApp)
- New green **“Refer friends on WhatsApp”** button on the profile screen — opens WhatsApp with a pre-filled FLAREX invite + the user's personal refer code (`FLAREX-<USERNAME>`); falls back to the system share sheet when WhatsApp isn't installed.

### Misc
- Neighbor reel pages pre-build their covers → visibly faster swiping.
- Version 2.4.0 (15), arm64-v8a native libs, stripped + zipaligned + signed (v1+v2+v3+v4).

## Install
1. Download `Flarex-v2.4.0-release.apk` to an Android 7.0+ (arm64) phone.
2. Allow “install from this source” when prompted.
3. Installing over an older FLAREX keeps all local data (posts, reels, chats).

## Contents
| File | Purpose |
|------|---------|
| `Flarex-v2.4.0-release.apk` | Signed release build (install this) |
| `Flarex-v2.4.0-release.apk.idsig` | v4 signature file for incremental installs |
| `flarex_source_code.zip` | Full Flutter source (252 files, incl. `reelzo/android/reelzo-release.keystore`) |

## Build recipe (from source)
```
flutter pub get
flutter build apk --release --target-platform android-arm64
bash scripts/strip_sign_v240.sh   # strip .so → zipalign → apksigner (keystore inside source zip)
```
