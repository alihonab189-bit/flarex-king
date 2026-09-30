#!/usr/bin/env python3
"""Render Reelzo architecture diagram HTML -> PNG via Playwright."""
import asyncio
import os
from playwright.async_api import async_playwright

HTML = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<style>
  * { margin: 0; padding: 0; box-sizing: border-box; }
  :root {
    --text: #1E1B2E; --text-sub: #6B6880; --text-muted: #9C99AD;
    --bg: #FFFFFF; --surface: #F8F7FB; --border: #E7E5F0;
    --connector: #9C99AD;
    --v1: #7C6FA8; --v2: #6B5E9B; --v3: #5A4E8E; --v4: #493E80; --v5: #3A305F;
  }
  body {
    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', 'Inter', system-ui, sans-serif;
    background: var(--bg); color: var(--text); -webkit-font-smoothing: antialiased;
  }
  #root { width: 1180px; margin: 0 auto; padding: 48px 44px 40px; background: #FFFFFF; }

  .flow-title { font-size: 26px; font-weight: 800; text-align: center; letter-spacing: -0.5px; }
  .flow-title .brand {
    background: linear-gradient(90deg, #7C3AED, #EC4899, #F59E0B);
    -webkit-background-clip: text; background-clip: text; color: transparent;
  }
  .flow-subtitle { font-size: 14px; color: var(--text-sub); text-align: center; margin-top: 8px; margin-bottom: 34px; }

  .phase-group { background: var(--surface); border-radius: 14px; padding: 18px 22px 18px; border: 1px solid var(--border); }
  .phase-title { font-size: 16px; font-weight: 700; padding: 9px 14px; border-radius: 8px; margin-bottom: 14px;
                 display: flex; align-items: center; justify-content: space-between; }
  .phase-title .hint { font-size: 11.5px; font-weight: 600; opacity: 0.72; letter-spacing: 0.2px; }
  .phase-steps { display: grid; grid-template-columns: repeat(6, 1fr); gap: 9px; }
  .phase-steps.four { grid-template-columns: repeat(4, 1fr); }
  .phase-steps.two { grid-template-columns: repeat(2, 1fr); }
  .phase-step { font-size: 12.5px; font-weight: 600; color: var(--text); padding: 9px 12px;
                background: #FFFFFF; border-radius: 8px; border: 1px solid var(--border); line-height: 1.35; }
  .phase-step .d { display: block; font-size: 10.5px; font-weight: 500; color: var(--text-muted); margin-top: 2px; }
  .step-num { display: inline-flex; width: 19px; height: 19px; align-items: center; justify-content: center;
              border-radius: 50%; font-size: 10.5px; font-weight: 700; margin-right: 7px; vertical-align: 1px;}

  /* Same-hue violet-gray progression, light -> deep */
  .p1 .phase-title { background: #F1EFF7; color: #3E3760; border-left: 4px solid #8B82B0; }
  .p1 .step-num { background: #E8E5F2; color: #4A4372; }
  .p2 .phase-title { background: #EBE8F4; color: #362F58; border-left: 4px solid #7C6FA8; }
  .p2 .step-num { background: #E0DCEF; color: #403868; }
  .p3 .phase-title { background: #E4E1F0; color: #2E2850; border-left: 4px solid #6B5E9B; }
  .p3 .step-num { background: #D8D3EA; color: #382F60; }
  .p4 .phase-title { background: #DDD9EC; color: #282248; border-left: 4px solid #5A4E8E; }
  .p4 .step-num { background: #D0CAE6; color: #302A56; }
  .p5 .phase-title { background: #D6D1E8; color: #221D40; border-left: 4px solid #493E80; }
  .p5 .step-num { background: #C8C1E2; color: #28224C; }

  .arrow-row { text-align: center; margin: 7px 0; }
  .arrow-row .a { color: var(--connector); font-size: 21px; line-height: 1; }
  .arrow-row .lbl { display: inline-block; margin-left: 10px; font-size: 11px; color: var(--text-sub);
                    background: #F4F2FA; border: 1px solid var(--border); border-radius: 20px; padding: 2px 10px;
                    vertical-align: 3px; font-weight: 600; }

  /* Backend split: demo vs firebase */
  .split { display: grid; grid-template-columns: 1fr 1fr; gap: 14px; }
  .split .half { background: #FFFFFF; border-radius: 10px; border: 1.5px solid var(--border); padding: 13px 15px; }
  .split .half.demo { border-color: #C9BFE8; background: #FBFAFE; }
  .split .half.fb   { border-color: #E8C9DA; background: #FEFAFC; }
  .half .h-title { font-size: 13px; font-weight: 800; margin-bottom: 9px; display: flex; align-items: center; gap: 7px; }
  .half .h-title .dot { width: 9px; height: 9px; border-radius: 50%; }
  .half.demo .h-title .dot { background: #7C6FA8; }
  .half.fb .h-title .dot { background: #EC4899; }
  .half .chips { display: flex; flex-wrap: wrap; gap: 6px; }
  .chip { font-size: 11px; font-weight: 600; padding: 4px 10px; border-radius: 20px;
          background: var(--surface); border: 1px solid var(--border); color: var(--text-sub); }
  .half .h-sub { font-size: 10.5px; color: var(--text-muted); margin-top: 8px; line-height: 1.45; }

  .flow-legend { display: flex; gap: 22px; justify-content: center; margin-top: 26px; padding: 13px 22px;
                 background: #F8F7FB; border-radius: 10px; border: 1px solid var(--border); }
  .legend-item { display: flex; align-items: center; gap: 7px; font-size: 12px; color: #55516B; }
  .legend-dot { width: 11px; height: 11px; border-radius: 3px; border: 2px solid; background: #fff; }
</style>
</head>
<body>
<div id="root">
  <div class="flow-title"><span class="brand">Reelzo</span> App Architecture</div>
  <div class="flow-subtitle">Flutter 3.47 · Dart · Riverpod · go_router &nbsp;|&nbsp; layered design with runtime-swappable backend (Demo ⇄ Firebase)</div>

  <div class="phase-group p1">
    <div class="phase-title"><span>Layer 1 · Presentation — 12 feature modules, 30+ screens</span><span class="hint">lib/features/</span></div>
    <div class="phase-steps">
      <div class="phase-step">Auth<span class="d">login · signup · OTP</span></div>
      <div class="phase-step">Shell<span class="d">glass tab bar</span></div>
      <div class="phase-step">Feed<span class="d">posts · comments</span></div>
      <div class="phase-step">Reels<span class="d">player · editor</span></div>
      <div class="phase-step">Stories<span class="d">viewer · stickers</span></div>
      <div class="phase-step">Chat<span class="d">DMs · calls</span></div>
      <div class="phase-step">Live<span class="d">viewer · go-live</span></div>
      <div class="phase-step">Creator<span class="d">insights · money</span></div>
      <div class="phase-step">Explore<span class="d">search · trends</span></div>
      <div class="phase-step">Profile<span class="d">saved · archive</span></div>
      <div class="phase-step">Notifications<span class="d">13 types</span></div>
      <div class="phase-step">Settings<span class="d">privacy · security</span></div>
    </div>
  </div>
  <div class="arrow-row"><span class="a">↓</span><span class="lbl">user actions · widgets</span></div>

  <div class="phase-group p2">
    <div class="phase-title"><span>Layer 2 · State — Riverpod Notifiers</span><span class="hint">lib/providers/</span></div>
    <div class="phase-steps">
      <div class="phase-step"><span class="step-num">1</span>sessionProvider<span class="d">auth state</span></div>
      <div class="phase-step"><span class="step-num">2</span>feedProvider<span class="d">like · save · pin</span></div>
      <div class="phase-step"><span class="step-num">3</span>reelsProvider<span class="d">engagement</span></div>
      <div class="phase-step"><span class="step-num">4</span>storyTrayProvider<span class="d">seen state</span></div>
      <div class="phase-step"><span class="step-num">5</span>chatListProvider<span class="d">conversations</span></div>
      <div class="phase-step"><span class="step-num">6</span>liveRoomProvider<span class="d">ambient room</span></div>
      <div class="phase-step"><span class="step-num">7</span>creatorStatsProvider<span class="d">analytics</span></div>
      <div class="phase-step"><span class="step-num">8</span>searchProvider<span class="d">debounced</span></div>
      <div class="phase-step"><span class="step-num">9</span>notificationsProvider<span class="d">grouped</span></div>
      <div class="phase-step"><span class="step-num">10</span>settingsProvider<span class="d">persisted</span></div>
    </div>
  </div>
  <div class="arrow-row"><span class="a">↓</span><span class="lbl">repository contracts (abstract classes)</span></div>

  <div class="phase-group p3">
    <div class="phase-title"><span>Layer 3 · Domain — Repository contracts + models</span><span class="hint">lib/data/repositories/ · lib/models/</span></div>
    <div class="phase-steps">
      <div class="phase-step">AuthRepository<span class="d">login · signup · switch</span></div>
      <div class="phase-step">ContentRepository<span class="d">feed · posts · reels</span></div>
      <div class="phase-step">ChatRepository<span class="d">messages · typing</span></div>
      <div class="phase-step">LiveRepository<span class="d">rooms · gifts</span></div>
      <div class="phase-step">StoriesRepository<span class="d">tray · archive</span></div>
      <div class="phase-step">NotificationRepository<span class="d">badge · read</span></div>
    </div>
  </div>
  <div class="arrow-row"><span class="a">↓</span><span class="lbl">FirebaseService.demoMode → runtime selection</span></div>

  <div class="phase-group p4">
    <div class="phase-title"><span>Layer 4 · Backend implementations — dual mode</span><span class="hint">lib/data/demo/ · lib/data/services/</span></div>
    <div class="split">
      <div class="half demo">
        <div class="h-title"><span class="dot"></span>Demo Mode (default)</div>
        <div class="chips">
          <span class="chip">demo_dataset.json</span><span class="chip">12 users</span>
          <span class="chip">20 posts · 10 reels</span><span class="chip">7 convs + live rooms</span>
          <span class="chip">simulated latency</span>
        </div>
        <div class="h-sub">Zero-config: bundled gradient media, auto-replies, ambient live comments. Offline-capable.</div>
      </div>
      <div class="half fb">
        <div class="h-title"><span class="dot"></span>Firebase Mode (--dart-define keys)</div>
        <div class="chips">
          <span class="chip">firebase_auth</span><span class="chip">cloud_firestore</span>
          <span class="chip">firebase_storage</span><span class="chip">firebase_messaging</span>
        </div>
        <div class="h-sub">Auto-activates when RZ_API_KEY is provided — same contracts, real backend, no code changes.</div>
      </div>
    </div>
  </div>
  <div class="arrow-row"><span class="a">↓</span><span class="lbl">platform channels · plugins</span></div>

  <div class="phase-group p5">
    <div class="phase-title"><span>Layer 5 · Platform & Infrastructure</span><span class="hint">android/ · pubspec.yaml</span></div>
    <div class="phase-steps four">
      <div class="phase-step">go_router<span class="d">25+ routes · shell</span></div>
      <div class="phase-step">shared_preferences<span class="d">session · settings</span></div>
      <div class="phase-step">image_picker · video_player<span class="d">media capture</span></div>
      <div class="phase-step">share_plus · cached_network_image<span class="d">share · media cache</span></div>
      <div class="phase-step">Android SDK 36<span class="d">minSdk 24 · arm64</span></div>
      <div class="phase-step">Inter variable font<span class="d">bundled offline</span></div>
      <div class="phase-step">CustomPaint<span class="d">charts · hearts FX</span></div>
      <div class="phase-step">CDN / assets<span class="d">gradient art</span></div>
    </div>
  </div>

  <div class="flow-legend">
    <div class="legend-item"><div class="legend-dot" style="border-color:#7C6FA8;"></div>Layer (top→down = dependency direction)</div>
    <div class="legend-item"><div class="legend-dot" style="border-color:#C9BFE8;background:#FBFAFE;"></div>Demo backend</div>
    <div class="legend-item"><div class="legend-dot" style="border-color:#E8C9DA;background:#FEFAFC;"></div>Firebase backend</div>
    <div class="legend-item"><div class="legend-dot" style="border-color:#E7E5F0;background:#fff;"></div>Component</div>
  </div>
</div>
</body>
</html>
"""

async def render():
    html_path = "/home/z/my-project/workdir/reelzo_arch.html"
    out_path = "/home/z/my-project/download/Reelzo_Architecture.png"
    with open(html_path, "w") as f:
        f.write(HTML)
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        page = await browser.new_page(viewport={"width": 1280, "height": 900},
                                      device_scale_factor=2)
        await page.goto(f"file://{html_path}", wait_until="networkidle")
        await page.wait_for_timeout(400)
        el = page.locator("#root")
        bbox = await el.bounding_box()
        if bbox:
            await page.set_viewport_size({"width": max(1280, int(bbox["width"] + 80)),
                                          "height": int(bbox["height"] + 80)})
            await page.wait_for_timeout(200)
        await el.screenshot(path=out_path)
        await browser.close()
    print(f"OK {out_path} ({os.path.getsize(out_path)/1024:.0f} KB)")

asyncio.run(render())
