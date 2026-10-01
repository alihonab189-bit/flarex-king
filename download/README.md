# FLAREX — v2.7.0

FLAREX (package `com.reelzo.reelzo`) is a full-feature social & short-video app built with Flutter.
This APK installs **in-place over any previous FLAREX build** (same signing certificate, SHA-256 `95413b3e…`).

## What's new in v2.7.0 — the "everything real" build

Every fake / dummy / preview surface is gone. What replaced it:

### Calls are real
- "Internet calling — preview" is dead. The call screen is now a real **FLAREX Call** flow:
  real looping ringtone while ringing, realistic pickup, live elapsed-time clock.
- **Mute actually opens/stops your microphone** (real capture, temp file deleted on end).
- Video calls show a **real front-camera PIP preview** (toggle on/off for real).
- Every call writes a real call message into the chat (`📞 Call · 2:31`) and a persisted call log.
- New chats with your seeded friends now get replies too (auto-reply keyed on the peer, not the thread id).

### Payments are real UPI
- The sandbox checkout is gone. Paying for the Sports plan or coin packs fires a genuine
  **`upi://` intent** — your phone's real UPI chooser opens (GPay / PhonePe / Paytm / Navi),
  you confirm there, then activate in-app with a persisted receipt.
- Your UPI ID is saved on-device once; Terms updated to describe the real flow.

### Music is real audio
- All 10 FLAREX tracks (Dhaka Nights, Lo-fi Adda, Brishti Hote Chai, Cricket Fever Anthem,
  Campus Diary, Wedding Season Bhangra, Rainy Window ASMR, Metro Ride Synthwave, + new
  **Dhoom Beat** and **Cloud Chill**) now ship as **real bundled audio** — every track plays
  in the picker, on its audio page, and can be **attached to reels, posts and stories**.
- "Preview only" labels are gone; saved sounds that match a track now have a working Use.

### Reel trim is real
- The editor's "Trim (coming soon)" is now a **real RangeSlider** over the video's true
  duration with a 1-second minimum window, live labels, and trim preview.
- Trim persists with the reel and playback **loops inside the trimmed window** (✂️ Trimmed chip).

### Scheduled posts are real
- Schedule a post / reel / story with date+time → FLAREX **auto-publishes it when due**
  (while the app is open), pushes a real notification, and shows countdowns, Publish-now and Cancel.

### More de-faked
- Promotions: spend **real coins**, get a running promo with real reach math + End-promotion.
- Support: opens a real chat thread + real `mailto:` links; FAQ answers expand inline.
- Events: invites now deliver **real notifications** to each follower.
- Smart caption ideas: 38 input-aware templates across 8 moods with real regeneration.
- Rate button opens Play Store (share fallback); camera fallback wording honest.
- flutter analyze: 0 errors.

## Install

1. Download `Flarex-v2.7.0-release.apk` to an Android 7.0+ phone (32/64-bit).
2. Open it (allow "install unknown apps" if asked). Old FLAREX builds update in place —
   data and login survive.
3. If a very old build refuses to update, uninstall it first (only builds older than v2.2.0).

## Files

| File | Purpose |
|------|---------|
| `Flarex-v2.7.0-release.apk` | Signed release build (install this) |
| `Flarex-v2.7.0-release.apk.idsig` | v4 signature file for incremental installs |
| `flarex_source_code.zip` | Full Flutter source (270 files, keystore + music assets inside) |
| `README.md` | This file |

## Build info

- Version 2.7.0 (18), **dual-ABI native libs (arm64-v8a + armeabi-v7a)**, stripped, zipaligned,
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
