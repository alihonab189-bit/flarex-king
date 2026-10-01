# FLAREX — v2.6.0

FLAREX (package `com.reelzo.reelzo`) is a full-feature social & short-video app built with Flutter.
This APK installs **in-place over any previous FLAREX build** (same signing certificate, SHA-256 `95413b3e…`).

## What's new in v2.6.0 — Sponsored everywhere

### Ads & sponsored now cover EVERY content surface
Until now only Reels had sponsored placements. The **same 6 Indian-market campaigns**
(Fantasy11, ShopKart, Zesty Eats, CryptoX, FlyGo, GLOW Beauty) now ride in all four feeds:

- **Sponsored Posts (Home feed)** — after every few organic posts a card renders EXACTLY like a
  normal post: brand header (avatar, name, "· Sponsored"), animated drawn creative, real like
  toggle, real share sheet, white CTA button that opens the advertiser in the browser.
  Comments honestly off for ads; save honestly declined ("Ads can't be saved").
- **Sponsored Stories** — a "Sponsored" ring tile sits in the stories tray. Tapping opens a
  FULL-SCREEN story-style viewer: top progress bar (12s auto-close), brand header, animated
  creative, swipe-down to close, tap-creative to open the advertiser.
- **Sponsored Lives** — a live-shopping ad card rides FIRST in the Live-now carousel looking
  like a real room (LIVE badge, "watching" count, Sponsored chip) with a real CTA link.
- **Reels** — unchanged from v2.4.0 (first ad after 3 reels, then every ~4).
- Every surface shares ONE visual language (extracted `widgets/ad_creative.dart`) and one
  "Why am I seeing this ad?" transparency sheet. Ads are synthetic: never stored, never
  persisted, never counted as organic engagement.

### Also in this build
- All v2.5.0 fixes kept: story viewer opens instantly (setState root-cause fix), story
  pinch-zoom/drag framing persisted end-to-end, reel/post/story audio fail-fast + verified
  playback + clip-unmute fallback, autoplay with viewport-driven audio slot on posts & reels.
- flutter analyze: 0 errors.

## Install

1. Download `Flarex-v2.6.0-release.apk` to an Android 7.0+ phone (32/64-bit).
2. Open it (allow "install unknown apps" if asked). Old FLAREX builds update in place —
   data and login survive.
3. If a very old build refuses to update, uninstall it first (only builds older than v2.2.0).

## Files

| File | Purpose |
|------|---------|
| `Flarex-v2.6.0-release.apk` | Signed release build (install this) |
| `Flarex-v2.6.0-release.apk.idsig` | v4 signature file for incremental installs |
| `flarex_source_code.zip` | Full Flutter source (255 files, keystore inside) |
| `README.md` | This file |

## Build info

- Version 2.6.0 (17), **dual-ABI native libs (arm64-v8a + armeabi-v7a)**, stripped, zipaligned,
  signed (v1+v2+v3+v4) — installs on 32-bit and 64-bit devices.
- Package `com.reelzo.reelzo`, minSdk 24, targetSdk 36.
- Cert SHA-256 `95413b3eda7d0ea6221b8d70e3de19ae5048f925c8aa0279c1ecac4c2be19f67` (unchanged since v2.2.0).

## Honest limits (by design)

- Calls remain "Internet calling — preview" (no WebRTC server).
- Subscription checkout is a UPI sandbox with receipts; gifts/coins/wallet are device-local.
- Sponsored placements use a local campaign catalog with real external links — no ad-network
  SDK, no tracking, nothing reads your messages.
- All data is device-local and persisted (no backend server).
