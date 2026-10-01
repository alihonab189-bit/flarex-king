# FLAREX KING — v2.8.1

FLAREX KING (package `com.reelzo.reelzo`) is a full-feature social & short-video app built with Flutter.
This APK installs **in-place over any previous FLAREX build** (same signing certificate, SHA-256 `95413b3e…`).

## What's new in v2.8.1 — the app is now "FLAREX KING"

- **Launcher name**: the icon now says **FLAREX KING** on your home screen & app drawer.
- **In-app rebrand**: every screen — splash, home wordmark, login, settings, about, terms,
  payments, calls, shares — now reads FLAREX KING.
- Brand lockups resized so the longer name fits perfectly on every screen width.

### Fixed & verified in this release
- **Comments can never hide again**: comments open as a full-screen page (feed, reels and post
  detail all use it) — the input bar resizes with the keyboard and nothing overlays it.
  Gallery photo attachment in comments works.
- **Profile picture persists for real**: the picked photo is copied into the app's documents
  folder (survives cache clears), stored in the state snapshot, and rendered everywhere —
  profile page, nav bar, chat list, comments, stories.
- **Edit profile is fully live**: name, username (real uniqueness check), bio, pronouns,
  link, private/public toggle — all applied on Save and reflected across the app instantly.
- **Post feed autoplay**: posts play automatically when ≥60% visible; only the most-visible
  post owns the audio, everything else pauses. If the attached music track ever fails,
  the clip unmutes itself so the post is never silent.
- **App icon**: FLAREX flare-mark icon across all densities (adaptive + legacy mipmaps).

### Carried from v2.7.0 (all still in)
- Real calls: looping ringtone, real microphone capture, front-camera PIP, elapsed clock,
  call messages + persisted call log.
- Real UPI payments: `upi://` intent opens your actual UPI app (GPay/PhonePe/Paytm/Navi),
  persisted receipts for Sports plans and coin packs.
- Real music: 10 bundled tracks (Dhaka Nights … Cloud Chill) attachable to reels/posts/stories,
  real RangeSlider trim with trimmed-window playback.
- Scheduled posts auto-publish when due (foreground), with countdown, Publish-now, Cancel.
- Real promotions (coin-funded), real support thread + `mailto:`, event invites as real
  notifications, 38-template caption generator.
- Sponsored placements in feed/reels/stories/live + WhatsApp refer button.
- flutter analyze: 0 errors.

## Install

1. Download `Flarex-v2.8.1-release.apk` to an Android 7.0+ phone (32/64-bit).
2. Open it (allow "install unknown apps" if asked). Old FLAREX builds update in place —
   data and login survive.
3. If a very old build refuses to update, uninstall it first (only builds older than v2.2.0).

## Files

| File | Purpose |
|------|---------|
| `Flarex-v2.8.1-release.apk` | Signed release build (install this) |
| `Flarex-v2.8.1-release.apk.idsig` | v4 signature file for incremental installs |
| `flarex_source_code.zip` | Full Flutter source (keystore + music assets inside) |
| `README.md` | This file |

## Build info

- Version 2.8.1 (20), **dual-ABI native libs (arm64-v8a + armeabi-v7a)**, stripped, zipaligned,
  signed (v1+v2+v3+v4) — installs on 32-bit and 64-bit devices.
- Package `com.reelzo.reelzo`, minSdk 24, targetSdk 36.
- Cert SHA-256 `95413b3eda7d0ea6221b8d70e3de19ae5048f925c8aa0279c1ecac4c2be19f67` (unchanged since v2.2.0).

## Honest limits (by design)

- Calls run device-to-device inside FLAREX's local world (no WebRTC server yet) — but the
  mic, camera, ringtone, timer and call log are all real.
- UPI payments open your real UPI app; final confirmation is user-attested in-app
  (no payment-gateway callback exists without a backend). Receipts persist on-device.
- Sponsored placements use a local campaign catalog with real external links — no ad-network
  SDK, no tracking, nothing reads your messages.
- Scheduled auto-publish runs while FLAREX is open (foreground scheduler).
- All data is device-local and persisted (no backend server).
